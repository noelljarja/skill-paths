defmodule SkillPaths.LLM.RouterTest do
  use ExUnit.Case, async: true

  alias SkillPaths.LLM
  alias SkillPaths.LLM.Health
  alias SkillPaths.LLM.TestAdapter

  @moduletag :capture_log

  @answer ~s({"ok": true})

  setup do
    health = start_supervised!({Health, name: nil, broadcast: false})
    %{health: health}
  end

  defp ask(providers, health, opts \\ []) do
    validate = fn
      %{"ok" => true} = object -> {:ok, object}
      _ -> {:error, "missing ok"}
    end

    LLM.ask_json("system", "user", validate, Keyword.merge([providers: providers, health: health, timeout_ms: 200], opts))
  end

  defp answering(name), do: TestAdapter.provider(name, fn _ -> {:ok, @answer} end)
  defp failing(name, reason), do: TestAdapter.provider(name, fn _ -> {:error, reason} end)

  test "returns the first provider's valid answer", %{health: health} do
    assert {:ok, %{"ok" => true}, meta} = ask([answering(:a), answering(:b)], health)
    assert meta.provider == :a
    assert [%{provider: :a, outcome: :ok}] = meta.attempts
  end

  test "the preferred provider goes first", %{health: health} do
    assert {:ok, _, %{provider: :b}} = ask([answering(:a), answering(:b)], health, prefer: :b)
  end

  test "falls back past errors, timeouts, crashes and unusable answers", %{health: health} do
    providers = [
      failing(:rate_limited, {:rate_limited, 10}),
      TestAdapter.provider(:hangs, fn _ -> Process.sleep(:infinity) end),
      TestAdapter.provider(:crashes, fn _ -> raise "boom" end),
      TestAdapter.provider(:rambles, fn _ -> {:ok, "Sure, here's a plan!"} end),
      TestAdapter.provider(:wrong_shape, fn _ -> {:ok, ~s({"ok": false})} end),
      answering(:works)
    ]

    assert {:ok, _, %{provider: :works, attempts: attempts}} = ask(providers, health)

    assert [
             {:rate_limited, {:error, {:rate_limited, 10}}},
             {:hangs, {:error, :timeout}},
             {:crashes, {:error, {:crashed, _}}},
             {:rambles, {:error, {:invalid_output, _}}},
             {:wrong_shape, {:error, {:invalid_output, "missing ok"}}},
             {:works, :ok}
           ] = Enum.map(attempts, &{&1.provider, &1.outcome})
  end

  test "when every provider fails it returns all attempts instead of raising", %{health: health} do
    assert {:error, [%{provider: :a}, %{provider: :b}]} =
             ask([failing(:a, :unauthorized), failing(:b, {:http_error, 500})], health)
  end

  test "no providers at all is just an empty failure", %{health: health} do
    assert {:error, []} = ask([], health)
  end

  test "a rate-limited provider is skipped on the next request", %{health: health} do
    {:error, _} = ask([failing(:a, {:rate_limited, 60})], health)

    assert {:ok, _, %{attempts: [%{provider: :a, outcome: {:skipped, :cooling_down}}, %{provider: :b}]}} =
             ask([answering(:a), answering(:b)], health)
  end

  test "simulated failures go through the same fallback path", %{health: health} do
    :ok = Health.simulate(health, :a, :bad_output)

    assert {:ok, _, %{provider: :b, attempts: [%{outcome: {:error, {:invalid_output, _}}} | _]}} =
             ask([answering(:a), answering(:b)], health, allow_simulation: true)
  end

  test "describe_attempts explains the fallback chain" do
    attempts = [
      %{label: "Gemini", outcome: {:error, :timeout}},
      %{label: "Groq", outcome: {:error, {:rate_limited, 30}}},
      %{label: "OpenRouter", outcome: :ok}
    ]

    assert LLM.describe_attempts(attempts) == "Gemini timed out → Groq rate limited (retry in 30s) → OpenRouter ✓"
  end
end
