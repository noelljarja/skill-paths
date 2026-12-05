defmodule SkillPaths.Skills.Terms do
  @moduledoc """
  Matches a short free-form term, such as a GitHub topic, to a graph skill.

  Terms are compared loosely: case, spaces and punctuation are ignored, and
  a `.js` suffix is optional, so "React.js", "reactjs", "react" and
  "github-actions" all find their skill. Graph names, the CV scan's aliases
  ("postgres", "k8s") and a few extra topic spellings are known.
  """

  alias SkillPaths.CV.Scan
  alias SkillPaths.Skills

  # Common GitHub topic spellings that aren't graph names or CV aliases.
  @extra %{
    "Golang" => ["go"],
    "Machine Learning" => ["deep-learning", "machine-learning", "neural-network"],
    "AI Engineering" => ["llm", "llms", "generative-ai", "genai"],
    "Tailwind" => ["tailwindcss"],
    "Prompt Engineering" => ["prompt-engineering", "prompts"],
    "Data Analytics" => ["data-analysis", "data-visualization"],
    "Data Engineering" => ["etl", "data-pipeline"]
  }

  # Built at compile time: normalised term => skill id. Graph names win over
  # aliases if two ever normalise to the same key.
  normalize = fn term -> term |> String.downcase() |> String.replace(~r/[^a-z0-9#+]/u, "") end
  names = Map.new(Skills.all(), &{normalize.(&1.name), &1.id})

  @index Scan.aliases()
         |> Map.merge(@extra, fn _name, aliases, extra -> aliases ++ extra end)
         |> Enum.flat_map(fn {name, terms} -> Enum.map(terms, &{normalize.(&1), Skills.find_by_name(name).id}) end)
         |> Map.new()
         |> Map.merge(names)

  @doc "The graph skill id for a term, or `nil`."
  @spec lookup(String.t()) :: Skills.Skill.id() | nil
  def lookup(term) when is_binary(term) do
    key = normalize(term)
    Map.get(@index, key) || Map.get(@index, String.replace_suffix(key, "js", ""))
  end

  def lookup(_term), do: nil

  defp normalize(term), do: term |> String.downcase() |> String.replace(~r/[^a-z0-9#+]/u, "")
end
