defmodule SkillPaths.Gaps.Gap do
  @moduledoc """
  One missing skill: the learner is at `current` and needs `required`.

  `reason` is `:goal` when the goal asks for the skill itself, or
  `{:foundation_for, ids}` when it was added because a targeted skill builds
  on it (React.js needs JavaScript).
  """

  alias SkillPaths.Skills.Skill

  @enforce_keys [:skill_id, :current, :required, :reason]
  defstruct [:skill_id, :current, :required, :reason, :note]

  @type reason :: :goal | {:foundation_for, [Skill.id()]}
  @type t :: %__MODULE__{
          skill_id: Skill.id(),
          current: SkillPaths.Skills.level(),
          required: 1..5,
          reason: reason(),
          note: String.t() | nil
        }

  @doc "Number of levels still to climb."
  @spec distance(t()) :: pos_integer()
  def distance(%__MODULE__{current: current, required: required}), do: required - current
end
