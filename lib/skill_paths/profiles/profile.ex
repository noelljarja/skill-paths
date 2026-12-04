defmodule SkillPaths.Profiles.Profile do
  @moduledoc """
  A learner: overall experience, the skills they have, and the goal they are
  working towards. The goal is a role ("Backend developer"), a project
  ("Build a RAG support bot") or a new stack ("Elixir").
  """
  use Ecto.Schema

  import Ecto.Changeset

  alias SkillPaths.Goals.TargetSkill
  alias SkillPaths.Paths.LearningPath
  alias SkillPaths.Profiles.ProfileSkill

  @type t :: %__MODULE__{}

  @goal_types [:role, :project, :stack]

  schema "profiles" do
    field :name, :string
    field :years_experience, :integer, default: 0
    field :goal_type, Ecto.Enum, values: @goal_types, default: :role
    field :goal_text, :string

    has_many :skills, ProfileSkill, preload_order: [asc: :skill_id]
    has_many :target_skills, TargetSkill
    has_many :learning_paths, LearningPath

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(profile, attrs) do
    profile
    |> cast(attrs, [:name, :years_experience, :goal_type, :goal_text])
    |> update_change(:name, &String.trim/1)
    |> validate_required([:name, :goal_type])
    |> validate_length(:name, max: 80)
    |> validate_length(:goal_text, max: 500)
    |> validate_number(:years_experience, greater_than_or_equal_to: 0, less_than_or_equal_to: 60)
  end

  @doc "Goal types, for forms."
  def goal_types, do: @goal_types
end
