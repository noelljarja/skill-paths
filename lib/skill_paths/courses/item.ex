defmodule SkillPaths.Courses.Item do
  @moduledoc """
  One slide in a step's course slideshow: a YouTube video or playlist (shown
  embedded), a course page on a free-learning site, or a search link.
  Videos, playlists and courses are only stored after their link was checked.
  """
  use Ecto.Schema

  import Ecto.Changeset

  @type kind :: :video | :playlist | :course | :search
  @type t :: %__MODULE__{}

  @kinds [:video, :playlist, :course, :search]

  @primary_key false
  embedded_schema do
    field :kind, Ecto.Enum, values: @kinds
    field :title, :string
    field :url, :string
    field :provider, :string
    field :youtube_id, :string
    field :thumbnail_url, :string
    field :note, :string
  end

  @doc false
  def changeset(item, attrs) do
    item
    |> cast(attrs, [:kind, :title, :url, :provider, :youtube_id, :thumbnail_url, :note])
    |> validate_required([:kind, :title, :url])
  end

  @doc "True for slides that play inside the page."
  @spec embedded?(t()) :: boolean()
  def embedded?(%__MODULE__{kind: kind}), do: kind in [:video, :playlist]
end
