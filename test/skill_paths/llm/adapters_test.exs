defmodule SkillPaths.LLM.AdaptersTest do
  use ExUnit.Case, async: true

  alias SkillPaths.LLM.Anthropic
  alias SkillPaths.LLM.Gemini
  alias SkillPaths.LLM.OpenAICompatible
  alias SkillPaths.LLM.Perplexity
  alias SkillPaths.LLM.ProviderConfig

  @messages [%{role: :system, content: "Be brief."}, %{role: :user, content: "Hi"}]

  defp config(adapter, stub, attrs \\ []) do
    [
      name: :test,
      label: "Test",
      adapter: adapter,
      model: "m-1",
      base_url: "https://llm.test/v1",
      api_key: "secret-key",
      req_options: [plug: {Req.Test, stub}, retry_delay: fn _ -> 0 end, retry_log_level: false]
    ]
    |> Keyword.merge(attrs)
    |> ProviderConfig.new()
  end

  describe "OpenAICompatible" do
    test "sends the model, messages and bearer key, and returns the text" do
      Req.Test.stub(:openai_ok, fn conn ->
        assert conn.request_path == "/v1/chat/completions"
        assert Plug.Conn.get_req_header(conn, "authorization") == ["Bearer secret-key"]
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        body = Jason.decode!(body)
        assert %{"model" => "m-1", "messages" => [%{"role" => "system"}, %{"role" => "user"}]} = body
        # No temperature configured (e.g. OpenAI reasoning models): none is sent.
        refute Map.has_key?(body, "temperature")

        Req.Test.json(conn, %{"choices" => [%{"message" => %{"content" => "Hello!"}}]})
      end)

      assert {:ok, "Hello!"} = OpenAICompatible.chat(config(OpenAICompatible, :openai_ok), @messages, [])
    end

    test "sends the temperature when one is configured" do
      Req.Test.stub(:openai_temp, fn conn ->
        {:ok, body, conn} = Plug.Conn.read_body(conn)
        assert %{"temperature" => 0.3} = Jason.decode!(body)
        Req.Test.json(conn, %{"choices" => [%{"message" => %{"content" => "ok"}}]})
      end)

      assert {:ok, "ok"} = OpenAICompatible.chat(config(OpenAICompatible, :openai_temp, temperature: 0.3), @messages, [])
    end

    test "a keyless provider (Ollama) sends no authorization header" do
      Req.Test.stub(:openai_keyless, fn conn ->
        assert Plug.Conn.get_req_header(conn, "authorization") == []
        Req.Test.json(conn, %{"choices" => [%{"message" => %{"content" => "ok"}}]})
      end)

      config = config(OpenAICompatible, :openai_keyless, api_key: nil, keyless: true)
      assert {:ok, "ok"} = OpenAICompatible.chat(config, @messages, [])
    end

    test "429 becomes rate_limited with the retry-after hint, without retrying" do
      Req.Test.expect(:openai_429, 1, fn conn ->
        conn |> Plug.Conn.put_resp_header("retry-after", "42") |> Plug.Conn.send_resp(429, "slow down")
      end)

      assert {:error, {:rate_limited, 42}} = OpenAICompatible.chat(config(OpenAICompatible, :openai_429), @messages, [])
    end

    test "401 becomes unauthorized" do
      Req.Test.stub(:openai_401, &Plug.Conn.send_resp(&1, 401, "bad key"))
      assert {:error, :unauthorized} = OpenAICompatible.chat(config(OpenAICompatible, :openai_401), @messages, [])
    end

    test "a 503 is retried, then succeeds" do
      Req.Test.expect(:openai_503, &Plug.Conn.send_resp(&1, 503, "busy"))

      Req.Test.expect(:openai_503, fn conn ->
        Req.Test.json(conn, %{"choices" => [%{"message" => %{"content" => "back"}}]})
      end)

      assert {:ok, "back"} = OpenAICompatible.chat(config(OpenAICompatible, :openai_503), @messages, [])
    end

    test "persistent 500s become an http_error" do
      Req.Test.stub(:openai_500, &Plug.Conn.send_resp(&1, 500, "boom"))
      assert {:error, {:http_error, 500}} = OpenAICompatible.chat(config(OpenAICompatible, :openai_500), @messages, [])
    end

    test "a transport timeout becomes :timeout" do
      Req.Test.stub(:openai_timeout, &Req.Test.transport_error(&1, :timeout))
      assert {:error, :timeout} = OpenAICompatible.chat(config(OpenAICompatible, :openai_timeout), @messages, [])
    end

    test "an empty choice list becomes empty_response" do
      Req.Test.stub(:openai_empty, &Req.Test.json(&1, %{"choices" => []}))
      assert {:error, :empty_response} = OpenAICompatible.chat(config(OpenAICompatible, :openai_empty), @messages, [])
    end
  end

  describe "Gemini" do
    test "puts the key in a header (never the URL) and maps roles and JSON mode" do
      Req.Test.stub(:gemini_ok, fn conn ->
        assert conn.request_path == "/v1/models/m-1:generateContent"
        assert conn.query_string == ""
        assert Plug.Conn.get_req_header(conn, "x-goog-api-key") == ["secret-key"]

        {:ok, body, conn} = Plug.Conn.read_body(conn)
        body = Jason.decode!(body)
        assert body["systemInstruction"] == %{"parts" => [%{"text" => "Be brief."}]}
        assert body["contents"] == [%{"role" => "user", "parts" => [%{"text" => "Hi"}]}]
        assert body["generationConfig"]["responseMimeType"] == "application/json"

        Req.Test.json(conn, %{"candidates" => [%{"content" => %{"parts" => [%{"text" => "{\"a\":"}, %{"text" => "1}"}]}}]})
      end)

      assert {:ok, ~s({"a":1})} = Gemini.chat(config(Gemini, :gemini_ok), @messages, json: true)
    end

    test "a blocked or empty candidate becomes empty_response" do
      Req.Test.stub(:gemini_empty, &Req.Test.json(&1, %{"promptFeedback" => %{"blockReason" => "SAFETY"}}))
      assert {:error, :empty_response} = Gemini.chat(config(Gemini, :gemini_empty), @messages, [])
    end
  end

  describe "Anthropic" do
    test "sends key and version headers, a top-level system prompt, and returns the text blocks" do
      Req.Test.stub(:anthropic_ok, fn conn ->
        assert conn.request_path == "/v1/messages"
        assert Plug.Conn.get_req_header(conn, "x-api-key") == ["secret-key"]
        assert Plug.Conn.get_req_header(conn, "anthropic-version") == ["2023-06-01"]
        assert Plug.Conn.get_req_header(conn, "authorization") == []

        {:ok, body, conn} = Plug.Conn.read_body(conn)
        body = Jason.decode!(body)
        assert body["system"] == "Be brief."
        assert body["messages"] == [%{"role" => "user", "content" => "Hi"}]
        assert is_integer(body["max_tokens"])
        refute Map.has_key?(body, "temperature")

        Req.Test.json(conn, %{
          "content" => [%{"type" => "thinking", "thinking" => "…"}, %{"type" => "text", "text" => "{\"a\":1}"}],
          "stop_reason" => "end_turn"
        })
      end)

      assert {:ok, ~s({"a":1})} = Anthropic.chat(config(Anthropic, :anthropic_ok), @messages, [])
    end

    test "maps auth errors and overload" do
      Req.Test.stub(:anthropic_401, &Plug.Conn.send_resp(&1, 401, "invalid x-api-key"))
      assert {:error, :unauthorized} = Anthropic.chat(config(Anthropic, :anthropic_401), @messages, [])

      Req.Test.stub(:anthropic_529, &Plug.Conn.send_resp(&1, 529, "overloaded"))
      assert {:error, {:http_error, 529}} = Anthropic.chat(config(Anthropic, :anthropic_529), @messages, [])
    end
  end

  describe "Perplexity (Agent API)" do
    test "posts instructions and input to /v1/agent and reads the output_text" do
      Req.Test.stub(:pplx_ok, fn conn ->
        assert conn.request_path == "/v1/agent"
        assert Plug.Conn.get_req_header(conn, "authorization") == ["Bearer secret-key"]

        {:ok, body, conn} = Plug.Conn.read_body(conn)
        body = Jason.decode!(body)
        assert body["instructions"] == "Be brief."
        assert body["input"] == [%{"type" => "message", "role" => "user", "content" => "Hi"}]
        refute Map.has_key?(body, "messages")

        Req.Test.json(conn, %{
          "status" => "completed",
          "output" => [
            %{"type" => "search_results", "results" => []},
            %{"type" => "message", "role" => "assistant", "content" => [%{"type" => "output_text", "text" => "Hello"}]}
          ]
        })
      end)

      assert {:ok, "Hello"} = Perplexity.chat(config(Perplexity, :pplx_ok, base_url: "https://llm.test"), @messages, [])
    end

    test "a failed run (HTTP 200, status failed) is an error" do
      Req.Test.stub(:pplx_failed, &Req.Test.json(&1, %{"status" => "failed", "output" => []}))
      assert {:error, :run_failed} = Perplexity.chat(config(Perplexity, :pplx_failed), @messages, [])
    end
  end

  test "inspecting a provider config never shows the key" do
    refute inspect(config(Gemini, :unused)) =~ "secret-key"
  end
end
