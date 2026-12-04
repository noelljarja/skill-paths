defmodule SkillPaths.Paths.LearningPath do
  @moduledoc """
  An ordered list of steps that closes a profile's skill gap.

  Paths are versioned: when the goal or targets change, the active path is
  marked `:superseded` and a new version takes over, keeping completed steps.
  `generated_by` names the LLM provider that enriched it, or `"offline"`;
  `llm_notes` explains any provider that failed along the way.
  """
  use Ecto.Schema

  alias SkillPaths.Paths.PathStep

  @type t :: %__MODULE__{}

  schema "learning_paths" do
    field :version, :integer
    field :status, Ecto.Enum, values: [:active, :superseded], default: :active
    field :generated_by, :string
    field :llm_notes, :string

    belongs_to :profile, SkillPaths.Profiles.Profile
    has_many :steps, PathStep, preload_order: [asc: :position]

    timestamps(type: :utc_datetime)
  end
end
