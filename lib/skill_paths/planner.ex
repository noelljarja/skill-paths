defmodule SkillPaths.Planner do
  @moduledoc """
  Ties profile, goal, gap and path together.

  The key question it answers is "what happens if the path changes?": when
  the learner edits skills, targets or the goal, `preview_replan/1` diffs the
  active path against the new gap *before* anything is saved, and
  `apply_replan/1` saves a new path version that keeps completed work and
  reuses the content of steps that are still needed.
  """
  alias SkillPaths.Gaps
  alias SkillPaths.Gaps.Gap
  alias SkillPaths.Goals
  alias SkillPaths.Paths
  alias SkillPaths.Paths.LearningPath
  alias SkillPaths.Paths.PathStep
  alias SkillPaths.Profiles
  alias SkillPaths.Profiles.Profile

  @type diff :: %{
          done: [PathStep.t()],
          kept: [PathStep.t()],
          changed: [{PathStep.t(), Gap.t()}],
          added: [Gap.t()],
          removed: [PathStep.t()]
        }

  @doc "The profile's current gap."
  @spec gaps(Profile.t()) :: [Gap.t()]
  def gaps(%Profile{} = profile) do
    Gaps.compute(Profiles.skill_levels(profile), Goals.list_targets(profile))
  end

  @doc """
  Builds and saves a fresh path for the current gap, replacing any active
  path. Options are passed to `Paths.create_path/3`.
  """
  @spec build_path(Profile.t(), keyword()) :: {:ok, LearningPath.t()} | {:error, term()}
  def build_path(%Profile{} = profile, opts \\ []) do
    Paths.create_path(profile.id, profile |> gaps() |> Paths.draft_steps(), opts)
  end

  @doc """
  Compares the active path with the current gap.

    * `done`: completed steps, always kept as history;
    * `kept`: open steps that are still needed unchanged;
    * `changed`: open steps whose levels moved (new target, new self-assessment);
    * `added`: gaps that have no step yet;
    * `removed`: open steps no longer needed (target met, removed or excluded).
  """
  @spec preview_replan(Profile.t(), LearningPath.t() | nil | :active) :: diff()
  def preview_replan(%Profile{} = profile, path \\ :active) do
    path = if path == :active, do: Paths.get_active_path(profile.id), else: path
    diff(path, gaps(profile))
  end

  @doc "Pure diff between a path (or `nil`) and a gap list."
  @spec diff(LearningPath.t() | nil, [Gap.t()]) :: diff()
  def diff(nil, gaps), do: %{done: [], kept: [], changed: [], added: gaps, removed: []}

  def diff(%LearningPath{steps: steps}, gaps) do
    {done, open} = Enum.split_with(steps, &(&1.status == :done))
    open_by_skill = Map.new(open, &{&1.skill_id, &1})
    gap_ids = MapSet.new(gaps, & &1.skill_id)

    {kept, changed, added} =
      Enum.reduce(gaps, {[], [], []}, fn gap, {kept, changed, added} ->
        case Map.fetch(open_by_skill, gap.skill_id) do
          {:ok, %PathStep{from_level: from, to_level: to} = step}
          when from == gap.current and to == gap.required ->
            {[step | kept], changed, added}

          {:ok, step} ->
            {kept, [{step, gap} | changed], added}

          :error ->
            {kept, changed, [gap | added]}
        end
      end)

    %{
      done: done,
      kept: Enum.reverse(kept),
      changed: Enum.reverse(changed),
      added: Enum.reverse(added),
      removed: Enum.reject(open, &(&1.skill_id in gap_ids))
    }
  end

  @doc "True if applying the diff would change the path."
  @spec changes?(diff()) :: boolean()
  def changes?(%{changed: changed, added: added, removed: removed}), do: changed != [] or added != [] or removed != []

  @doc """
  Saves a new path version for the current gap: completed steps first (as
  history), then one step per gap, reusing the summary/project/resources of
  open steps for the same skill.
  """
  @spec apply_replan(Profile.t(), keyword()) :: {:ok, LearningPath.t()} | {:error, term()}
  def apply_replan(%Profile{} = profile, opts \\ []) do
    {steps, generated_by} =
      case Paths.get_active_path(profile.id) do
        nil -> {[], "offline"}
        path -> {path.steps, path.generated_by}
      end

    {done, open} = Enum.split_with(steps, &(&1.status == :done))
    open_by_skill = Map.new(open, &{&1.skill_id, &1})

    history = Enum.map(done, &Map.from_struct/1)
    drafts = for gap <- gaps(profile), do: carry_over(Paths.draft_step(gap), open_by_skill[gap.skill_id], gap)

    Paths.create_path(profile.id, history ++ drafts, Keyword.put_new(opts, :generated_by, generated_by))
  end

  # No open step for this skill yet: use the fresh draft.
  defp carry_over(draft, nil, _gap), do: draft

  # Same levels: the step is unchanged, keep everything it had.
  defp carry_over(draft, %PathStep{from_level: from, to_level: to} = step, %Gap{current: from, required: to}) do
    Map.merge(draft, Map.take(step, [:summary, :project, :resources, :est_hours, :status]))
  end

  # Levels moved: the old text mentions old levels, so only keep resources and status.
  defp carry_over(draft, %PathStep{} = step, _gap), do: %{draft | resources: step.resources, status: step.status}
end
