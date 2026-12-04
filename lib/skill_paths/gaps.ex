defmodule SkillPaths.Gaps do
  @moduledoc """
  Gap analysis: which skills the goal needs that the learner doesn't have yet.

  Pure functions over plain data (levels map + targets), so they're easy to
  test and reuse for "what if" previews when the path changes.

  Rules:

    * a target the learner already meets is not a gap;
    * excluded targets are ignored;
    * every targeted skill pulls in the skills it builds on (its ancestors in
      the graph) at a foundation level, unless the learner excluded them or
      already has them;
    * gaps are ordered foundations first (`Skills.sort_by_prerequisites/1`).
  """

  alias SkillPaths.Gaps.Gap
  alias SkillPaths.Skills

  @foundation_level 2

  @typedoc "Anything with skill_id, target_level and excluded (e.g. a TargetSkill)."
  @type target :: %{
          required(:skill_id) => Skills.Skill.id(),
          required(:target_level) => 1..5,
          optional(:excluded) => boolean(),
          optional(:reason) => String.t() | nil,
          optional(any()) => any()
        }

  @doc """
  Computes the gap for a learner with `levels` (`%{skill_id => level}`)
  working towards `targets`.
  """
  @spec compute(%{Skills.Skill.id() => Skills.level()}, [target()]) :: [Gap.t()]
  def compute(levels, targets) do
    {active, excluded} = Enum.split_with(targets, &(not Map.get(&1, :excluded, false)))
    excluded_ids = MapSet.new(excluded, & &1.skill_id)
    goal_ids = MapSet.new(active, & &1.skill_id)

    goal_gaps =
      for target <- active do
        %Gap{
          skill_id: target.skill_id,
          current: Map.get(levels, target.skill_id, 0),
          required: target.target_level,
          reason: :goal,
          note: Map.get(target, :reason)
        }
      end

    foundation_gaps =
      active
      |> Enum.flat_map(fn target ->
        for ancestor <- Skills.ancestors(target.skill_id), do: {ancestor.id, target.skill_id}
      end)
      |> Enum.reject(fn {id, _for} -> id in goal_ids or id in excluded_ids end)
      |> Enum.group_by(fn {id, _for} -> id end, fn {_id, for_id} -> for_id end)
      |> Enum.map(fn {id, for_ids} ->
        %Gap{
          skill_id: id,
          current: Map.get(levels, id, 0),
          required: @foundation_level,
          reason: {:foundation_for, Enum.uniq(for_ids)}
        }
      end)

    (goal_gaps ++ foundation_gaps)
    |> Enum.filter(&(&1.current < &1.required))
    |> sort()
  end

  @doc "Orders gaps so foundations come before the skills that build on them."
  @spec sort([Gap.t()]) :: [Gap.t()]
  def sort(gaps) do
    by_id = Map.new(gaps, &{&1.skill_id, &1})
    gaps |> Enum.map(& &1.skill_id) |> Skills.sort_by_prerequisites() |> Enum.map(&Map.fetch!(by_id, &1))
  end

  @doc "Skills the learner already meets for the goal (for the \"you have\" list)."
  @spec met(%{Skills.Skill.id() => Skills.level()}, [target()]) :: [target()]
  def met(levels, targets) do
    Enum.filter(targets, fn target ->
      not Map.get(target, :excluded, false) and Map.get(levels, target.skill_id, 0) >= target.target_level
    end)
  end
end
