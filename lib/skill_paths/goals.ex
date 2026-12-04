defmodule SkillPaths.Goals do
  @moduledoc """
  What a profile's goal requires: target skills and levels.

  Targets come from three sources: a curated template, the LLM goal
  interpreter, or the learner adding them by hand. A new suggestion
  replaces earlier template/LLM targets. It never touches manual targets or
  skills the learner excluded, so the learner always has the last word.
  """
  import Ecto.Query

  alias Ecto.Multi
  alias SkillPaths.Goals.TargetSkill
  alias SkillPaths.Goals.Templates
  alias SkillPaths.Profiles.Profile
  alias SkillPaths.Repo
  alias SkillPaths.Skills

  @typedoc "A suggested target, from a template or an LLM."
  @type suggestion :: %{
          required(:skill_id) => Skills.Skill.id(),
          required(:target_level) => 1..5,
          optional(:reason) => String.t() | nil
        }

  @mentioned_level 3

  @doc "The profile's targets, foundations first."
  @spec list_targets(Profile.t() | integer()) :: [TargetSkill.t()]
  def list_targets(%Profile{id: id}), do: list_targets(id)

  def list_targets(profile_id) do
    targets = Repo.all(from t in TargetSkill, where: t.profile_id == ^profile_id)
    order = targets |> Enum.map(& &1.skill_id) |> Skills.sort_by_prerequisites()
    Enum.sort_by(targets, &Enum.find_index(order, fn id -> id == &1.skill_id end))
  end

  @doc """
  Offline suggestion for a goal: the best-matching template plus any graph
  skills the goal names directly ("learn Kubernetes and Terraform").
  Returns `{template_or_nil, suggestions}`.
  """
  @spec offline_suggestions(String.t() | nil) :: {Templates.t() | nil, [suggestion()]}
  def offline_suggestions(goal_text) do
    template = Templates.best_match(goal_text)

    from_template =
      case template do
        nil -> []
        %{name: name, skills: skills} -> Enum.map(skills, &Map.put(&1, :reason, "Part of the #{name} template"))
      end

    mentioned =
      for skill <- mentioned_skills(goal_text) do
        %{skill_id: skill.id, target_level: @mentioned_level, reason: "Named in your goal"}
      end

    {template, Enum.uniq_by(from_template ++ mentioned, & &1.skill_id)}
  end

  defp mentioned_skills(nil), do: []

  defp mentioned_skills(goal_text) do
    Enum.filter(Skills.all(), fn skill ->
      pattern = Regex.compile!("(?<![\\w.#+])" <> Regex.escape(skill.name) <> "(?![\\w#+])", "iu")
      Regex.match?(pattern, goal_text)
    end)
  end

  @doc """
  Replaces the profile's template/LLM targets with `suggestions`.

  Manual and excluded targets are kept as they are; earlier template/LLM
  targets missing from the new suggestion are removed.
  """
  @spec apply_suggestions(Profile.t(), [suggestion()], :template | :llm) ::
          {:ok, [TargetSkill.t()]} | {:error, term()}
  def apply_suggestions(%Profile{id: profile_id}, suggestions, source) when source in [:template, :llm] do
    existing = Repo.all(from t in TargetSkill, where: t.profile_id == ^profile_id)
    locked = for t <- existing, t.source == :manual or t.excluded, into: MapSet.new(), do: t.skill_id
    suggested_ids = MapSet.new(suggestions, & &1.skill_id)

    stale_ids =
      for t <- existing, t.skill_id not in locked, t.skill_id not in suggested_ids, do: t.skill_id

    multi =
      Multi.delete_all(
        Multi.new(),
        :stale,
        from(t in TargetSkill, where: t.profile_id == ^profile_id and t.skill_id in ^stale_ids)
      )

    suggestions
    |> Enum.reject(&(&1.skill_id in locked))
    |> Enum.reduce(multi, fn suggestion, multi ->
      changeset =
        TargetSkill.changeset(%TargetSkill{profile_id: profile_id}, Map.put(suggestion, :source, source))

      Multi.insert(multi, {:target, suggestion.skill_id}, changeset,
        on_conflict: {:replace, [:target_level, :source, :reason, :updated_at]},
        conflict_target: [:profile_id, :skill_id]
      )
    end)
    |> Repo.transaction()
    |> case do
      {:ok, _changes} -> {:ok, list_targets(profile_id)}
      {:error, _step, reason, _changes} -> {:error, reason}
    end
  end

  @doc "Adds (or re-includes) a target chosen by the learner."
  def put_manual_target(%Profile{id: profile_id}, skill_id, target_level, reason \\ nil) do
    %TargetSkill{profile_id: profile_id}
    |> TargetSkill.changeset(%{
      skill_id: skill_id,
      target_level: target_level,
      source: :manual,
      excluded: false,
      reason: reason || "Added by you"
    })
    |> Repo.insert(
      on_conflict: {:replace, [:target_level, :source, :excluded, :reason, :updated_at]},
      conflict_target: [:profile_id, :skill_id],
      returning: true
    )
  end

  @doc """
  Excludes or re-includes a target. An excluded skill drops out of the gap,
  and later suggestions won't add it back.
  """
  def set_excluded(%Profile{id: profile_id}, skill_id, excluded?) when is_boolean(excluded?) do
    {count, _} =
      Repo.update_all(
        from(t in TargetSkill, where: t.profile_id == ^profile_id and t.skill_id == ^skill_id),
        set: [excluded: excluded?, updated_at: DateTime.utc_now(:second)]
      )

    if count == 1, do: :ok, else: {:error, :not_found}
  end

  @doc "Removes every target, e.g. when the learner changes goal entirely."
  def clear_targets(%Profile{id: profile_id}) do
    Repo.delete_all(from t in TargetSkill, where: t.profile_id == ^profile_id)
    :ok
  end
end
