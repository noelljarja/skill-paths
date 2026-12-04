defmodule SkillPaths.LLM.JSONOutput do
  @moduledoc """
  Gets a JSON object out of model text.

  Models wrap JSON in prose or Markdown fences even when asked not to, so
  this tries the raw text, then a fenced block, then the outermost `{…}`.
  Anything that still isn't a JSON object is an `:invalid_output` failure,
  which makes the router try the next provider.
  """

  @spec decode(String.t()) :: {:ok, map()} | {:error, {:invalid_output, String.t()}}
  def decode(text) when is_binary(text) do
    text
    |> candidates()
    |> Enum.find_value({:error, {:invalid_output, "no JSON object in the reply"}}, fn candidate ->
      case Jason.decode(candidate) do
        {:ok, %{} = object} -> {:ok, object}
        _ -> nil
      end
    end)
  end

  defp candidates(text) do
    fenced =
      case Regex.run(~r/```(?:json)?\s*(.*?)```/s, text, capture: :all_but_first) do
        [inner] -> [inner]
        nil -> []
      end

    outer =
      with {first, _} <- :binary.match(text, "{"),
           [{last, _} | _] <- text |> :binary.matches("}") |> Enum.reverse() do
        [binary_part(text, first, last - first + 1)]
      else
        _ -> []
      end

    [String.trim(text) | fenced ++ outer]
  end
end
