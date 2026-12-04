defmodule SkillPaths.LLM.OpenAICompatible do
  @moduledoc """
  Adapter for the OpenAI-style `/chat/completions` API.

  One module serves Groq, OpenRouter, xAI Grok and a local Ollama: they
  differ only in base URL, model and key, which come from `ProviderConfig`.
  JSON output is requested through the prompt rather than `response_format`,
  because not every model on these free tiers supports that parameter.
  """
  @behaviour SkillPaths.LLM.Provider

  alias SkillPaths.LLM.HTTP
  alias SkillPaths.LLM.ProviderConfig

  @impl true
  def chat(%ProviderConfig{} = config, messages, _opts) do
    body = %{
      model: config.model,
      temperature: 0.3,
      messages: Enum.map(messages, &%{role: to_string(&1.role), content: &1.content})
    }

    with {:ok, response} <- HTTP.post_json(config, config.base_url <> "/chat/completions", body, headers(config)) do
      extract_text(response)
    end
  end

  defp headers(%ProviderConfig{keyless: true}), do: []
  defp headers(%ProviderConfig{api_key: key}), do: [{"authorization", "Bearer " <> key}]

  defp extract_text(%{"choices" => [%{"message" => %{"content" => text}} | _]}) when is_binary(text) and text != "",
    do: {:ok, text}

  defp extract_text(_response), do: {:error, :empty_response}
end
