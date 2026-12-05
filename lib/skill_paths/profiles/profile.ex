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
  alias SkillPaths.Profiles.Links
  alias SkillPaths.Profiles.ProfileSkill

  @type t :: %__MODULE__{}

  @goal_types [:role, :project, :stack]

  schema "profiles" do
    field :name, :string
    field :years_experience, :integer, default: 0
    field :goal_type, Ecto.Enum, values: @goal_types, default: :role
    field :goal_text, :string
    field :github_url, :string
    # Never cast from form params: set only through Profiles.set_pin/3.
    field :pin_hash, :string, redact: true
    field :pin_failed_attempts, :integer, default: 0
    field :pin_locked_until, :utc_datetime

    has_many :skills, ProfileSkill, preload_order: [asc: :skill_id]
    has_many :target_skills, TargetSkill
    has_many :learning_paths, LearningPath

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(profile, attrs) do
    profile
    |> cast(attrs, [:name, :years_experience, :goal_type, :goal_text, :github_url])
    |> update_change(:name, &String.trim/1)
    |> blank_years_to_zero()
    |> validate_required([:name, :goal_type])
    |> validate_length(:name, max: 80)
    |> validate_length(:goal_text, max: 500)
    |> validate_number(:years_experience, greater_than_or_equal_to: 0, less_than_or_equal_to: 60)
    |> normalize_github_url()
  end

  # A cleared "Years of experience" field means none yet (the column is NOT NULL).
  defp blank_years_to_zero(changeset) do
    if get_field(changeset, :years_experience) == nil,
      do: put_change(changeset, :years_experience, 0),
      else: changeset
  end

  # Stored as https://github.com/<user>; anything else gets the reason why.
  defp normalize_github_url(changeset) do
    case get_change(changeset, :github_url) do
      nil ->
        changeset

      url ->
        case Links.github(url) do
          {:ok, normalized, _user} -> put_change(changeset, :github_url, normalized)
          {:error, message} -> add_error(changeset, :github_url, message)
        end
    end
  end

  @doc "Goal types, for forms."
  def goal_types, do: @goal_types
end
