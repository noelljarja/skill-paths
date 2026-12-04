defmodule SkillPaths.LLM.OpenAICompatible do
  @moduledoc """
  Adapter for the OpenAI-style `/chat/completions` API.

  One module serves OpenAI (ChatGPT), Groq, OpenRouter, xAI Grok and a local
  Ollama: they differ only in base URL, model and key, which come from
  `ProviderConfig`. JSON output is requested through the prompt rather than
  `response_format`, because not every model supports that parameter.
  """
  @behaviour SkillPaths.LLM.Provider

  alias SkillPaths.LLM.HTTP
  alias SkillPaths.LLM.ProviderConfig

  @impl true
  def chat(%ProviderConfig{} = config, messages, _opts) do
    body =
      maybe_put_temperature(
        %{model: config.model, messages: Enum.map(messages, &%{role: to_string(&1.role), content: &1.content})},
        config.temperature
      )

    with {:ok, response} <- HTTP.post_json(config, config.base_url <> "/chat/completions", body, headers(config)) do
      extract_text(response)
    end
  end

  defp maybe_put_temperature(body, nil), do: body
  defp maybe_put_temperature(body, temperature), do: Map.put(body, :temperature, temperature)

  defp headers(%ProviderConfig{keyless: true}), do: []
  defp headers(%ProviderConfig{api_key: key}), do: [{"authorization", "Bearer " <> key}]

  defp extract_text(%{"choices" => [%{"message" => %{"content" => text}} | _]}) when is_binary(text) and text != "",
    do: {:ok, text}

  defp extract_text(_response), do: {:error, :empty_response}
end
