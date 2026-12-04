defmodule SkillPaths.Profiles.ProfileSkill do
  @moduledoc "A skill the learner already has, at a level from 1 to 5."
  use Ecto.Schema

  import Ecto.Changeset

  alias SkillPaths.Skills

  @type t :: %__MODULE__{}

  schema "profile_skills" do
    field :skill_id, :integer
    field :level, :integer
    field :years, :integer, default: 0

    belongs_to :profile, SkillPaths.Profiles.Profile

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(profile_skill, attrs) do
    profile_skill
    |> cast(attrs, [:skill_id, :level, :years])
    |> validate_required([:skill_id, :level])
    |> Skills.validate_skill(:skill_id)
    |> Skills.validate_level(:level)
    |> validate_number(:years, greater_than_or_equal_to: 0, less_than_or_equal_to: 60)
    |> unique_constraint([:profile_id, :skill_id], message: "is already in the profile")
  end
end
