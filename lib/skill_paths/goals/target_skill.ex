defmodule SkillPaths.Goals.TargetSkill do
  @moduledoc """
  A skill the goal requires, and the level it requires it at.

  `source` records who decided it: a curated `:template`, the `:llm` goal
  interpreter, or the learner (`:manual`). Learners can exclude a skill
  instead of deleting it, so a later re-suggestion doesn't bring it back.
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias SkillPaths.Skills

  @type t :: %__MODULE__{}

  @sources [:template, :llm, :manual]

  schema "target_skills" do
    field :skill_id, :integer
    field :target_level, :integer
    field :source, Ecto.Enum, values: @sources
    field :excluded, :boolean, default: false
    field :reason, :string

    belongs_to :profile, SkillPaths.Profiles.Profile

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(target, attrs) do
    target
    |> cast(attrs, [:skill_id, :target_level, :source, :excluded, :reason])
    |> validate_required([:skill_id, :target_level, :source])
    |> Skills.validate_skill(:skill_id)
    |> Skills.validate_level(:target_level)
    |> validate_length(:reason, max: 500)
    |> unique_constraint([:profile_id, :skill_id], message: "is already a target")
  end
end
