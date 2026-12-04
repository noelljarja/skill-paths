defmodule SkillPaths.Progress do
  @moduledoc """
  Moving through a learning path.

  Completing a step marks it done **and** raises the learner's level for that
  skill in one transaction, so the profile, the gap and the path never
  disagree. The result names the next step to work on.
  """
  alias Ecto.Multi
  alias SkillPaths.Paths
  alias SkillPaths.Paths.LearningPath
  alias SkillPaths.Paths.PathStep
  alias SkillPaths.Profiles
  alias SkillPaths.Repo

  @type result :: %{step: PathStep.t(), path: LearningPath.t(), next: PathStep.t() | nil}

  @doc """
  Marks a pending step done, records the learner's `evidence` note, and
  raises their skill to the step's target level.
  """
  @spec complete_step(PathStep.t(), String.t() | nil) :: {:ok, result()} | {:error, term()}
  def complete_step(%PathStep{status: :done}, _evidence), do: {:error, :already_done}

  def complete_step(%PathStep{} = step, evidence) do
    %LearningPath{profile_id: profile_id} = path = Repo.get!(LearningPath, step.learning_path_id)

    Multi.new()
    |> Multi.update(:step, PathStep.complete_changeset(step, blank_to_nil(evidence)))
    |> Multi.run(:skill, fn _repo, _changes ->
      Profiles.raise_skill(profile_id, step.skill_id, step.to_level)
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{step: step}} -> {:ok, result(step, path)}
      {:error, _name, reason, _changes} -> {:error, reason}
    end
  end

  @doc "Skips a step the learner decided not to do. The skill level is unchanged."
  @spec skip_step(PathStep.t()) :: {:ok, result()} | {:error, term()}
  def skip_step(%PathStep{} = step), do: step |> PathStep.skip_changeset() |> update_and_report()

  @doc "Puts a done or skipped step back to pending. Skill levels are never lowered."
  @spec reopen_step(PathStep.t()) :: {:ok, result()} | {:error, term()}
  def reopen_step(%PathStep{} = step), do: step |> PathStep.reopen_changeset() |> update_and_report()

  defp update_and_report(changeset) do
    with {:ok, step} <- Repo.update(changeset) do
      {:ok, result(step, Repo.get!(LearningPath, step.learning_path_id))}
    end
  end

  defp result(step, path) do
    path = Repo.preload(path, :steps, force: true)
    %{step: step, path: path, next: Paths.next_step(path)}
  end

  defp blank_to_nil(nil), do: nil

  defp blank_to_nil(text) do
    case String.trim(text) do
      "" -> nil
      trimmed -> trimmed
    end
  end
end
