defmodule SkillPaths.Paths.PathStep do
  @moduledoc """
  One step of a learning path: raise one skill from `from_level` to `to_level`.

  `summary`, `project` and `resources` start as deterministic text and are
  replaced by LLM-written content when a provider answers. `evidence` keeps
  what the learner said they did when completing the step.
  """
  use Ecto.Schema

  import Ecto.Changeset

  @type t :: %__MODULE__{}

  @statuses [:pending, :done, :skipped]

  schema "path_steps" do
    field :skill_id, :integer
    field :position, :integer
    field :from_level, :integer
    field :to_level, :integer
    field :title, :string
    field :summary, :string
    field :project, :string
    field :resources, {:array, :string}, default: []
    field :est_hours, :integer
    field :status, Ecto.Enum, values: @statuses, default: :pending
    field :evidence, :string
    field :completed_at, :utc_datetime

    belongs_to :learning_path, SkillPaths.Paths.LearningPath

    timestamps(type: :utc_datetime)
  end

  @doc "Marks the step done, keeping the learner's note as evidence."
  def complete_changeset(step, evidence) do
    step
    |> change(status: :done, completed_at: DateTime.utc_now(:second))
    |> put_change(:evidence, evidence)
    |> validate_length(:evidence, max: 2000)
  end

  @doc "Marks the step skipped (the learner chose not to do it)."
  def skip_changeset(step), do: change(step, status: :skipped)

  @doc "Puts a step back to pending."
  def reopen_changeset(step), do: change(step, status: :pending, completed_at: nil, evidence: nil)

  @doc "Replaces deterministic text with LLM-written content."
  def enrich_changeset(step, attrs) do
    step
    |> cast(attrs, [:summary, :project, :resources, :est_hours])
    |> validate_number(:est_hours, greater_than: 0, less_than_or_equal_to: 400)
  end

  def statuses, do: @statuses
end
