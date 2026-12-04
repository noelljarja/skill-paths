defmodule SkillPaths.LLM.Perplexity do
  @moduledoc """
  Adapter for Perplexity's Agent API (`POST /v1/agent`), which replaced the
  Sonar chat-completions API in September 2026. Paid: needs API credits.

  The system prompt goes in `instructions` and the user turn in `input`. No
  web-search tool is requested: these prompts are about the skill graph, and
  search citations would only add noise to the JSON answer. A run can fail
  with HTTP 200 and `"status": "failed"`, so the status is checked too.
  """
  @behaviour SkillPaths.LLM.Provider

  alias SkillPaths.LLM.HTTP
  alias SkillPaths.LLM.ProviderConfig

  @max_output_tokens 4096

  @impl true
  def chat(%ProviderConfig{} = config, messages, _opts) do
    {system, conversation} = Enum.split_with(messages, &(&1.role == :system))

    body =
      maybe_put_instructions(
        %{
          model: config.model,
          max_output_tokens: @max_output_tokens,
          input: Enum.map(conversation, &%{type: "message", role: to_string(&1.role), content: &1.content})
        },
        system
      )

    headers = [{"authorization", "Bearer " <> config.api_key}]

    with {:ok, response} <- HTTP.post_json(config, config.base_url <> "/v1/agent", body, headers) do
      extract_text(response)
    end
  end

  defp maybe_put_instructions(body, []), do: body

  defp maybe_put_instructions(body, system), do: Map.put(body, :instructions, Enum.map_join(system, "\n\n", & &1.content))

  defp extract_text(%{"status" => "failed"}), do: {:error, :run_failed}

  defp extract_text(%{"output" => output}) when is_list(output) do
    text =
      for %{"type" => "message", "content" => content} when is_list(content) <- output,
          %{"type" => "output_text", "text" => text} when is_binary(text) <- content,
          into: "",
          do: text

    if text == "", do: {:error, :empty_response}, else: {:ok, text}
  end

  defp extract_text(_response), do: {:error, :empty_response}
end
