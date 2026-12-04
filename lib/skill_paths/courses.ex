defmodule SkillPaths.Courses do
  @moduledoc """
  Free courses and videos for learning-path steps.

  Lists are cached per skill and target level (`course_lists`), so every path
  with a step to that level, in any profile or path version, shares them,
  and the AI and link checks run once instead of on every page view.
  `find/2` runs `SkillPaths.Agent.CourseFinder` and stores what survived the
  checks; "search again" simply runs it once more.
  """
  import Ecto.Query

  alias SkillPaths.Agent.CourseFinder
  alias SkillPaths.Agent.Result
  alias SkillPaths.Courses.CourseList
  alias SkillPaths.Paths.PathStep
  alias SkillPaths.Repo

  @doc "Cached lists for the given steps, keyed by `{skill_id, to_level}`."
  @spec lists_for([PathStep.t()]) :: %{{integer(), integer()} => CourseList.t()}
  def lists_for(steps) do
    skill_ids = steps |> Enum.map(& &1.skill_id) |> Enum.uniq()

    from(c in CourseList, where: c.skill_id in ^skill_ids)
    |> Repo.all()
    |> Map.new(&{{&1.skill_id, &1.level}, &1})
  end

  @doc "The cache key of a step."
  @spec key(PathStep.t()) :: {integer(), integer()}
  def key(%PathStep{skill_id: skill_id, to_level: level}), do: {skill_id, level}

  @doc """
  Finds and stores courses for a step, replacing any cached list. Options go
  to `CourseFinder.find/4`.
  """
  @spec find(PathStep.t(), keyword()) :: {:ok, CourseList.t()} | {:error, Ecto.Changeset.t()}
  def find(%PathStep{} = step, opts \\ []) do
    result = CourseFinder.find(step.skill_id, step.from_level, step.to_level, opts)
    store(step.skill_id, step.to_level, result)
  end

  defp store(skill_id, level, %Result{value: %{items: items}} = result) do
    attrs = %{skill_id: skill_id, level: level, source: Result.explain(result), by_ai: result.source == :llm}

    %CourseList{}
    |> CourseList.changeset(attrs, items)
    |> Repo.insert(
      on_conflict: {:replace, [:items, :source, :by_ai, :updated_at]},
      conflict_target: [:skill_id, :level],
      returning: true
    )
  end
end
