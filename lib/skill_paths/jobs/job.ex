defmodule SkillPaths.Jobs.Job do
  @moduledoc """
  A worldwide remote job from one of the public job APIs, with the graph
  skills it asks for (found once, when it's fetched).
  """

  @type source :: :remotive | :jobicy | :himalayas

  @type t :: %__MODULE__{
          id: String.t(),
          source: source(),
          title: String.t(),
          company: String.t() | nil,
          url: String.t(),
          location: String.t(),
          salary: String.t() | nil,
          published_at: DateTime.t() | nil,
          tags: [String.t()],
          skill_ids: [integer()],
          title_skill_ids: [integer()]
        }

  @enforce_keys [:id, :source, :title, :url]
  defstruct [
    :id,
    :source,
    :title,
    :company,
    :url,
    :salary,
    :published_at,
    location: "Worldwide",
    tags: [],
    skill_ids: [],
    title_skill_ids: []
  ]

  @doc "The source's display name."
  @spec source_name(source()) :: String.t()
  def source_name(:remotive), do: "Remotive"
  def source_name(:jobicy), do: "Jobicy"
  def source_name(:himalayas), do: "Himalayas"

  @doc "The source's home page, for attribution."
  @spec source_url(source()) :: String.t()
  def source_url(:remotive), do: "https://remotive.com"
  def source_url(:jobicy), do: "https://jobicy.com"
  def source_url(:himalayas), do: "https://himalayas.app"
end
