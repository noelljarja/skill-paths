defmodule SkillPaths.Skills do
  @moduledoc """
  The skill graph from `priv/repo/skills.json`, a forest where a skill may
  build on a parent skill (TypeScript → JavaScript, Azure DevOps → Azure → DevOps).

  The graph is versioned reference data, so it is compiled into this module:
  lookups are plain map access and never touch the database. Editing the JSON
  file recompiles the module (`@external_resource`).

  Skill levels use one scale everywhere: 1 (awareness) to 5 (expert).
  """

  alias SkillPaths.Skills.Skill

  @source Path.expand("../../priv/repo/skills.json", __DIR__)
  @external_resource @source

  @skills @source |> File.read!() |> JSON.decode!() |> Enum.map(&Skill.new/1)
  @by_id Map.new(@skills, &{&1.id, &1})
  @children_ids Enum.group_by(@skills, & &1.parent_id, & &1.id)
  @sorted Enum.sort_by(@skills, &String.downcase(&1.name))

  @level_names %{
    1 => "Awareness",
    2 => "Beginner",
    3 => "Intermediate",
    4 => "Advanced",
    5 => "Expert"
  }

  @min_level 1
  @max_level 5

  @typedoc "Proficiency from 1 (awareness) to 5 (expert); 0 means not known."
  @type level :: 0..5

  @doc "All skills, sorted by name."
  @spec all() :: [Skill.t()]
  def all, do: @sorted

  @doc "Fetches a skill by id, or `nil` if the graph has no such skill."
  @spec get(Skill.id()) :: Skill.t() | nil
  def get(id), do: Map.get(@by_id, id)

  @doc "Like `get/1` but raises for an unknown id."
  @spec get!(Skill.id()) :: Skill.t()
  def get!(id), do: Map.fetch!(@by_id, id)

  @doc "True if `id` names a skill in the graph."
  @spec exists?(term()) :: boolean()
  def exists?(id), do: Map.has_key?(@by_id, id)

  @doc "Name of the skill, used in prompts and the UI."
  @spec name(Skill.id()) :: String.t()
  def name(id), do: get!(id).name

  @doc "Finds a skill by name, ignoring case and surrounding spaces."
  @spec find_by_name(String.t()) :: Skill.t() | nil
  def find_by_name(name) when is_binary(name) do
    wanted = name |> String.trim() |> String.downcase()
    Enum.find(@skills, &(String.downcase(&1.name) == wanted))
  end

  @doc "Direct children of a skill (or the root skills for `nil`)."
  @spec children(Skill.id() | nil) :: [Skill.t()]
  def children(id), do: @children_ids |> Map.get(id, []) |> Enum.map(&get!/1)

  @doc "Ancestors of a skill, nearest first: Azure DevOps → [Azure, DevOps]."
  @spec ancestors(Skill.id()) :: [Skill.t()]
  def ancestors(id) do
    id
    |> get!()
    |> Stream.unfold(fn
      %Skill{parent_id: nil} -> nil
      %Skill{parent_id: parent_id} -> parent_id |> get!() |> then(&{&1, &1})
    end)
    |> Enum.to_list()
  end

  @doc """
  Sorts skill ids so every skill comes after the skills it builds on, and
  related skills stay together (JavaScript, TypeScript, Angular, then Python…).
  """
  @spec sort_by_prerequisites([Skill.id()]) :: [Skill.id()]
  def sort_by_prerequisites(ids), do: Enum.sort_by(ids, &lineage_key/1)

  defp lineage_key(id) do
    [get!(id) | ancestors(id)]
    |> Enum.reverse()
    |> Enum.map(&String.downcase(&1.name))
  end

  @doc "Case-insensitive name search for autocomplete, best matches first."
  @spec search(String.t(), pos_integer()) :: [Skill.t()]
  def search(query, limit \\ 8) do
    case query |> String.trim() |> String.downcase() do
      "" ->
        []

      q ->
        @sorted
        |> Enum.filter(&String.contains?(String.downcase(&1.name), q))
        |> Enum.sort_by(&if(String.starts_with?(String.downcase(&1.name), q), do: 0, else: 1))
        |> Enum.take(limit)
    end
  end

  @doc "Human name for a level: 3 → \"Intermediate\"."
  @spec level_name(level()) :: String.t()
  def level_name(0), do: "None"
  def level_name(level), do: Map.fetch!(@level_names, level)

  @doc "Valid levels for forms and validation."
  @spec levels() :: Range.t()
  def levels, do: @min_level..@max_level

  @doc "Changeset validation: `field` must hold the id of a skill in the graph."
  @spec validate_skill(Ecto.Changeset.t(), atom()) :: Ecto.Changeset.t()
  def validate_skill(changeset, field) do
    Ecto.Changeset.validate_change(changeset, field, fn ^field, id ->
      if exists?(id), do: [], else: [{field, "is not in the skill graph"}]
    end)
  end

  @doc "Changeset validation: `field` must be a level from 1 to 5."
  @spec validate_level(Ecto.Changeset.t(), atom()) :: Ecto.Changeset.t()
  def validate_level(changeset, field) do
    Ecto.Changeset.validate_number(changeset, field,
      greater_than_or_equal_to: @min_level,
      less_than_or_equal_to: @max_level
    )
  end
end
