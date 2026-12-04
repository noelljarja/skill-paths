defmodule SkillPaths.LLM.Anthropic do
  @moduledoc """
  Adapter for Anthropic's Messages API (Claude). Paid: needs API credits.

  System messages go in the top-level `system` field; the key goes in the
  `x-api-key` header.
  """
  @behaviour SkillPaths.LLM.Provider

  alias SkillPaths.LLM.HTTP
  alias SkillPaths.LLM.ProviderConfig

  @api_version "2023-06-01"
  @max_tokens 4096

  @impl true
  def chat(%ProviderConfig{} = config, messages, _opts) do
    {system, conversation} = Enum.split_with(messages, &(&1.role == :system))

    body =
      %{
        model: config.model,
        max_tokens: @max_tokens,
        messages: Enum.map(conversation, &%{role: to_string(&1.role), content: &1.content})
      }
      |> put_system(system)
      |> put_temperature(config.temperature)

    headers = [{"x-api-key", config.api_key}, {"anthropic-version", @api_version}]

    with {:ok, response} <- HTTP.post_json(config, config.base_url <> "/messages", body, headers) do
      extract_text(response)
    end
  end

  defp put_system(body, []), do: body
  defp put_system(body, system), do: Map.put(body, :system, Enum.map_join(system, "\n\n", & &1.content))

  defp put_temperature(body, nil), do: body
  defp put_temperature(body, temperature), do: Map.put(body, :temperature, temperature)

  defp extract_text(%{"content" => blocks}) when is_list(blocks) do
    case blocks |> Enum.filter(&(&1["type"] == "text")) |> Enum.map_join(& &1["text"]) do
      "" -> {:error, :empty_response}
      text -> {:ok, text}
    end
  end

  defp extract_text(_response), do: {:error, :empty_response}
end
