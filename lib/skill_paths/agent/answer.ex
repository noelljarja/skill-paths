defmodule SkillPaths.Agent.Answer do
  @moduledoc """
  Helpers shared by the agent features for building prompts and checking
  what a model sent back. Models are told to answer with skill ids from the
  graph; these functions accept only ids (or exact names) that really exist,
  levels in range, and bounded text.
  """

  alias SkillPaths.Skills

  @doc "The skill graph as prompt lines: `75: Python (part of Backend)`."
  @spec graph_listing() :: String.t()
  def graph_listing do
    Enum.map_join(Skills.all(), "\n", fn skill ->
      parent = if skill.parent_id, do: " (part of #{Skills.name(skill.parent_id)})", else: ""
      "#{skill.id}: #{skill.name}#{parent}"
    end)
  end

  @doc """
  The graph skill an answer entry refers to: its `skill_id` (integer or
  numeric string), or failing that an exact `name`. `nil` when neither
  points at a skill in the graph.
  """
  @spec skill(map()) :: Skills.Skill.t() | nil
  def skill(%{"skill_id" => id}) when is_integer(id), do: Skills.get(id)

  def skill(%{"skill_id" => id} = entry) when is_binary(id) do
    case Integer.parse(id) do
      {int, ""} -> Skills.get(int)
      _ -> skill(Map.delete(entry, "skill_id"))
    end
  end

  def skill(%{"name" => name}) when is_binary(name), do: Skills.find_by_name(name)
  def skill(_entry), do: nil

  @doc "A level from 1 to 5, or `nil`. Floats are rounded."
  @spec level(term()) :: Skills.level() | nil
  def level(level) when is_float(level), do: level(round(level))
  def level(level) when is_integer(level) and level in 1..5, do: level
  def level(_level), do: nil

  @doc "Trimmed text cut to `max` characters, or `nil` for anything that isn't text."
  @spec text(term(), pos_integer()) :: String.t() | nil
  def text(value, max) when is_binary(value) do
    case value |> String.trim() |> String.slice(0, max) do
      "" -> nil
      text -> text
    end
  end

  def text(_value, _max), do: nil

  @doc """
  Checks a "current skills" answer (CV or GitHub reading): `name`,
  `years_experience` and `skills` with graph ids, levels and evidence.
  Unknown skills and bad levels are dropped, but an answer that is mostly
  unknown skills is rejected, so the router tries the next provider.
  """
  @spec profile_answer(term()) :: {:ok, SkillPaths.CV.Scan.t()} | {:error, String.t()}
  def profile_answer(%{"skills" => skills} = answer) when is_list(skills) do
    valid = skills |> Enum.map(&profile_skill/1) |> Enum.reject(&is_nil/1) |> Enum.uniq_by(& &1.skill_id)

    if skills != [] and length(valid) * 2 < length(skills) do
      {:error, "mostly skills outside the graph"}
    else
      {:ok,
       %{
         name: text(answer["name"], 80),
         years_experience: years(answer["years_experience"]),
         skills: Enum.sort_by(valid, &{-&1.level, String.downcase(Skills.name(&1.skill_id))})
       }}
    end
  end

  def profile_answer(_answer), do: {:error, "no skills list"}

  defp profile_skill(%{} = entry) do
    with %Skills.Skill{id: id} <- skill(entry),
         level when is_integer(level) <- level(entry["level"]) do
      %{skill_id: id, level: level, evidence: text(entry["evidence"], 160) || ""}
    end
  end

  defp profile_skill(_entry), do: nil

  defp years(years) when is_integer(years) and years in 0..60, do: years
  defp years(years) when is_float(years), do: years(round(years))
  defp years(_years), do: nil
end
