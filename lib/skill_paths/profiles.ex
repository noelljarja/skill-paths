defmodule SkillPaths.Profiles do
  @moduledoc """
  Learner profiles: who they are, which skills they have at which level, and
  the goal they're working towards.
  """
  import Ecto.Query

  alias SkillPaths.Profiles.Profile
  alias SkillPaths.Profiles.ProfileSkill
  alias SkillPaths.Repo
  alias SkillPaths.Skills

  @doc "All profiles, newest first."
  @spec list_profiles() :: [Profile.t()]
  def list_profiles do
    Repo.all(from p in Profile, order_by: [desc: p.inserted_at, desc: p.id], preload: :skills)
  end

  @doc "Fetches a profile with its skills and targets loaded."
  @spec get_profile!(integer() | String.t()) :: Profile.t()
  def get_profile!(id) do
    Profile
    |> Repo.get!(id)
    |> Repo.preload([:skills, :target_skills])
  end

  def create_profile(attrs) do
    %Profile{}
    |> Profile.changeset(attrs)
    |> Repo.insert()
  end

  @doc """
  Creates a profile with its skills in one insert, as from a reviewed CV.
  `skills` are `%{skill_id: id, level: level}` maps; any invalid one fails
  the whole insert with its error on the changeset.
  """
  @spec create_profile_with_skills(map(), [map()]) :: {:ok, Profile.t()} | {:error, Ecto.Changeset.t()}
  def create_profile_with_skills(attrs, skills) do
    %Profile{}
    |> Profile.changeset(attrs)
    |> Ecto.Changeset.put_assoc(:skills, Enum.map(skills, &ProfileSkill.changeset(%ProfileSkill{}, &1)))
    |> Repo.insert()
  end

  def update_profile(%Profile{} = profile, attrs) do
    profile
    |> Profile.changeset(attrs)
    |> Repo.update()
  end

  def delete_profile(%Profile{} = profile), do: Repo.delete(profile)

  def change_profile(%Profile{} = profile, attrs \\ %{}), do: Profile.changeset(profile, attrs)

  @doc """
  Adds a skill to the profile, or updates its level and years if it is
  already there.
  """
  def put_skill(%Profile{id: profile_id}, attrs) do
    %ProfileSkill{profile_id: profile_id}
    |> ProfileSkill.changeset(attrs)
    |> Repo.insert(
      on_conflict: {:replace, [:level, :years, :updated_at]},
      conflict_target: [:profile_id, :skill_id],
      returning: true
    )
  end

  def change_skill(%ProfileSkill{} = skill \\ %ProfileSkill{}, attrs \\ %{}) do
    ProfileSkill.changeset(skill, attrs)
  end

  @doc "Removes a skill from the profile. Removing a missing skill is a no-op."
  def remove_skill(%Profile{id: profile_id}, skill_id) do
    Repo.delete_all(from s in ProfileSkill, where: s.profile_id == ^profile_id and s.skill_id == ^skill_id)
    :ok
  end

  @doc """
  Raises a skill to at least `level`. Never lowers it: finishing a beginner
  step doesn't undo an advanced self-assessment.
  """
  def raise_skill(profile_id, skill_id, level) do
    current = Repo.get_by(ProfileSkill, profile_id: profile_id, skill_id: skill_id)

    cond do
      is_nil(current) ->
        %ProfileSkill{profile_id: profile_id}
        |> ProfileSkill.changeset(%{skill_id: skill_id, level: level})
        |> Repo.insert()

      current.level < level ->
        current |> ProfileSkill.changeset(%{level: level}) |> Repo.update()

      true ->
        {:ok, current}
    end
  end

  @doc "The learner's levels as `%{skill_id => level}`."
  @spec skill_levels(Profile.t() | integer()) :: %{Skills.Skill.id() => Skills.level()}
  def skill_levels(%Profile{id: id}), do: skill_levels(id)

  def skill_levels(profile_id) when is_integer(profile_id) do
    from(s in ProfileSkill, where: s.profile_id == ^profile_id, select: {s.skill_id, s.level})
    |> Repo.all()
    |> Map.new()
  end
end
