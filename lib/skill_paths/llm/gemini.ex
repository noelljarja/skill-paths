defmodule SkillPaths.LLM.Gemini do
  @moduledoc """
  Adapter for Google's Gemini `generateContent` API (Google AI Studio free tier).

  The key goes in the `x-goog-api-key` header, never in the URL, so it can't
  leak through request logs. With `json: true` Gemini is asked for JSON
  output natively (`responseMimeType`).
  """
  @behaviour SkillPaths.LLM.Provider

  alias SkillPaths.LLM.HTTP
  alias SkillPaths.LLM.ProviderConfig

  @impl true
  def chat(%ProviderConfig{} = config, messages, opts) do
    {system, conversation} = Enum.split_with(messages, &(&1.role == :system))

    body =
      put_system(
        %{
          contents: Enum.map(conversation, &%{role: role(&1.role), parts: [%{text: &1.content}]}),
          generationConfig: generation_config(opts)
        },
        system
      )

    url = "#{config.base_url}/models/#{config.model}:generateContent"

    with {:ok, response} <- HTTP.post_json(config, url, body, [{"x-goog-api-key", config.api_key}]) do
      extract_text(response)
    end
  end

  defp role(:assistant), do: "model"
  defp role(_user), do: "user"

  defp generation_config(opts) do
    if Keyword.get(opts, :json, false),
      do: %{temperature: 0.3, responseMimeType: "application/json"},
      else: %{temperature: 0.3}
  end

  defp put_system(body, []), do: body

  defp put_system(body, system) do
    Map.put(body, :systemInstruction, %{parts: Enum.map(system, &%{text: &1.content})})
  end

  defp extract_text(%{"candidates" => [%{"content" => %{"parts" => parts}} | _]}) do
    case Enum.map_join(parts, &Map.get(&1, "text", "")) do
      "" -> {:error, :empty_response}
      text -> {:ok, text}
    end
  end

  defp extract_text(_response), do: {:error, :empty_response}
end
