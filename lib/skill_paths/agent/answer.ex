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
end
