defmodule SkillPaths.Paths do
  @moduledoc """
  Learning paths: ordered steps that close a skill gap.

  `draft_steps/1` turns gaps into steps with deterministic text. That text is
  the offline baseline, and the LLM enricher may replace it later. Saving a
  path supersedes the active one, so a profile always has at most one active
  path and a history of earlier versions.
  """
  import Ecto.Query

  alias Ecto.Multi
  alias SkillPaths.Gaps.Gap
  alias SkillPaths.Paths.LearningPath
  alias SkillPaths.Paths.PathStep
  alias SkillPaths.Repo
  alias SkillPaths.Skills

  @hours_per_level %{1 => 4, 2 => 10, 3 => 20, 4 => 40, 5 => 60}

  @typedoc "Attributes of a step before it's saved."
  @type draft :: %{
          skill_id: Skills.Skill.id(),
          from_level: Skills.level(),
          to_level: 1..5,
          title: String.t(),
          summary: String.t(),
          project: String.t(),
          resources: [String.t()],
          est_hours: pos_integer(),
          status: :pending | :done | :skipped
        }

  @doc "The active path with its steps, or `nil` if the profile has none."
  @spec get_active_path(integer()) :: LearningPath.t() | nil
  def get_active_path(profile_id) do
    Repo.one(
      from p in LearningPath,
        where: p.profile_id == ^profile_id and p.status == :active,
        preload: :steps
    )
  end

  @doc "How many path versions the profile has had."
  @spec count_versions(integer()) :: non_neg_integer()
  def count_versions(profile_id) do
    Repo.aggregate(from(p in LearningPath, where: p.profile_id == ^profile_id), :count)
  end

  @doc "Fetches a step, raising if it doesn't exist."
  def get_step!(id), do: Repo.get!(PathStep, id)

  @doc "Deterministic step drafts for a list of gaps, in the gaps' order."
  @spec draft_steps([Gap.t()]) :: [draft()]
  def draft_steps(gaps), do: Enum.map(gaps, &draft_step/1)

  @doc "Deterministic draft for one gap."
  @spec draft_step(Gap.t()) :: draft()
  def draft_step(%Gap{skill_id: skill_id, current: current, required: required} = gap) do
    name = Skills.name(skill_id)

    %{
      skill_id: skill_id,
      from_level: current,
      to_level: required,
      title: "#{name}: #{Skills.level_name(current)} → #{Skills.level_name(required)}",
      summary: summary(gap, name),
      project: project(name, required),
      resources: ["Official #{name} documentation", "A hands-on #{name} course or tutorial"],
      est_hours: estimate_hours(current, required),
      status: :pending
    }
  end

  @doc "Rough effort to climb from one level to another, in hours."
  @spec estimate_hours(Skills.level(), 1..5) :: non_neg_integer()
  def estimate_hours(from, to) when to > from do
    Enum.sum_by((from + 1)..to, &Map.fetch!(@hours_per_level, &1))
  end

  def estimate_hours(_from, _to), do: 0

  defp summary(%Gap{reason: :goal, current: current, required: required, note: note}, name) do
    base =
      "Your goal needs #{name} at #{Skills.level_name(required)} level; you're at #{Skills.level_name(current)}."

    if note in [nil, ""], do: base, else: base <> " " <> note
  end

  defp summary(%Gap{reason: {:foundation_for, ids}}, name) do
    builds = Enum.map_join(ids, ", ", &Skills.name/1)
    "#{name} is the foundation for #{builds}. Get the basics in place first."
  end

  defp project(name, level) when level <= 2,
    do: "Follow a getting-started guide for #{name} and build a tiny demo you can run."

  defp project(name, 3), do: "Build a small but complete project with #{name} and push it to a public repository."

  defp project(name, 4), do: "Use #{name} in a realistic project with tests, error handling and a deployment."

  defp project(name, 5), do: "Teach it: write a guide or contribute a fix to an open-source #{name} project."

  @doc """
  Saves `drafts` as the profile's new active path, superseding the current one.

  Options: `:generated_by` (provider name, default `"offline"`) and
  `:llm_notes` (why providers failed, shown in the UI).
  """
  @spec create_path(integer(), [draft() | map()], keyword()) ::
          {:ok, LearningPath.t()} | {:error, term()}
  def create_path(profile_id, drafts, opts \\ []) do
    now = DateTime.utc_now(:second)

    Multi.new()
    |> Multi.update_all(
      :supersede,
      from(p in LearningPath, where: p.profile_id == ^profile_id and p.status == :active),
      set: [status: :superseded, updated_at: now]
    )
    |> Multi.run(:path, fn repo, _changes ->
      repo.insert(%LearningPath{
        profile_id: profile_id,
        version: count_versions(profile_id) + 1,
        generated_by: Keyword.get(opts, :generated_by, "offline"),
        llm_notes: Keyword.get(opts, :llm_notes)
      })
    end)
    |> Multi.run(:steps, fn repo, %{path: path} ->
      # SQLite's insert_all needs every row to carry the same columns.
      blank_row = Map.new(step_fields(), &{&1, nil})

      rows =
        drafts
        |> Enum.with_index(1)
        |> Enum.map(fn {draft, position} ->
          blank_row
          |> Map.merge(Map.take(draft, step_fields()))
          |> Map.merge(%{learning_path_id: path.id, position: position, inserted_at: now, updated_at: now})
        end)

      {count, _} = repo.insert_all(PathStep, rows)
      {:ok, count}
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{path: path}} -> {:ok, Repo.preload(path, :steps)}
      {:error, _step, reason, _changes} -> {:error, reason}
    end
  end

  defp step_fields do
    ~w(skill_id from_level to_level title summary project resources est_hours status evidence completed_at)a
  end

  @doc """
  Records who wrote the path's content (a provider label or `"offline"`) and
  the attempt trace, then returns the path with fresh steps.
  """
  @spec update_path_source(LearningPath.t(), String.t(), String.t() | nil) :: {:ok, LearningPath.t()} | {:error, term()}
  def update_path_source(%LearningPath{} = path, generated_by, notes) do
    with {:ok, path} <- path |> Ecto.Changeset.change(generated_by: generated_by, llm_notes: notes) |> Repo.update() do
      {:ok, Repo.preload(path, :steps, force: true)}
    end
  end

  @doc "Updates a step's LLM-written content."
  def enrich_step(%PathStep{} = step, attrs), do: step |> PathStep.enrich_changeset(attrs) |> Repo.update()

  @doc "The step to work on next: the first pending one, or `nil` when done."
  @spec next_step(LearningPath.t()) :: PathStep.t() | nil
  def next_step(%LearningPath{steps: steps}), do: Enum.find(steps, &(&1.status == :pending))

  @doc "Progress numbers for the path header."
  @spec progress(LearningPath.t()) :: %{
          done: non_neg_integer(),
          total: non_neg_integer(),
          percent: 0..100,
          hours_left: non_neg_integer()
        }
  def progress(%LearningPath{steps: steps}) do
    {finished, open} = Enum.split_with(steps, &(&1.status in [:done, :skipped]))
    done = Enum.count(finished, &(&1.status == :done))
    total = length(steps)

    %{
      done: done,
      total: total,
      percent: if(total == 0, do: 100, else: div(length(finished) * 100, total)),
      hours_left: Enum.sum_by(open, & &1.est_hours)
    }
  end
end
