defmodule SkillPaths.Courses.CourseList do
  @moduledoc "The checked courses and videos for one skill at one target level."
  use Ecto.Schema

  import Ecto.Changeset

  alias SkillPaths.Courses.Item

  @type t :: %__MODULE__{}

  schema "course_lists" do
    field :skill_id, :integer
    field :level, :integer
    # Where the list came from, for the UI: "Written by Google Gemini", "Offline result…".
    field :source, :string
    field :by_ai, :boolean, default: false

    embeds_many :items, Item, on_replace: :delete

    timestamps(type: :utc_datetime)
  end

  @doc false
  def changeset(list, attrs, items) do
    list
    |> cast(attrs, [:skill_id, :level, :source, :by_ai])
    |> validate_required([:skill_id, :level])
    |> put_embed(:items, items)
  end
end
