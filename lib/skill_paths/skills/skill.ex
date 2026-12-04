defmodule SkillPaths.Skills.Skill do
  @moduledoc """
  A node of the skill graph. `parent_id` points at the broader skill it builds
  on (TypeScript builds on JavaScript), or is `nil` for a root skill.
  """

  @enforce_keys [:id, :name]
  defstruct [:id, :name, :parent_id]

  @type id :: pos_integer()
  @type t :: %__MODULE__{id: id(), name: String.t(), parent_id: id() | nil}

  @doc "Builds a skill from a decoded `skills.json` entry."
  @spec new(map()) :: t()
  def new(%{"id" => id, "name" => name} = attrs) when is_integer(id) and is_binary(name) do
    %__MODULE__{id: id, name: name, parent_id: attrs["parent_id"]}
  end
end
