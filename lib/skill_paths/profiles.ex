defmodule SkillPaths.Profiles do
  @moduledoc """
  Learner profiles: who they are, which skills they have at which level, and
  the goal they're working towards.
  """
  import Ecto.Query

  alias SkillPaths.Profiles.Pin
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

  # --- PIN -------------------------------------------------------------------

  @max_pin_attempts 5
  @pin_lockout_minutes 15

  @doc "True when the profile is protected by a PIN."
  @spec pin?(Profile.t()) :: boolean()
  def pin?(%Profile{pin_hash: hash}), do: is_binary(hash)

  @doc """
  Sets (or replaces) the profile's PIN after checking its format and the
  confirmation. Replacing it changes the fingerprint, which locks every
  browser that had unlocked the old PIN.
  """
  @spec set_pin(Profile.t(), String.t() | nil, String.t() | nil) ::
          {:ok, Profile.t()} | {:error, :invalid_pin | :pin_mismatch}
  def set_pin(%Profile{} = profile, pin, confirmation) do
    cond do
      not Pin.valid_format?(pin) -> {:error, :invalid_pin}
      pin != confirmation -> {:error, :pin_mismatch}
      true -> update_pin_fields(profile, %{pin_hash: Pin.hash(pin), pin_failed_attempts: 0, pin_locked_until: nil})
    end
  end

  @doc "Removes the PIN: the profile is open again."
  @spec remove_pin(Profile.t()) :: {:ok, Profile.t()}
  def remove_pin(%Profile{} = profile) do
    update_pin_fields(profile, %{pin_hash: nil, pin_failed_attempts: 0, pin_locked_until: nil})
  end

  @doc """
  Checks a PIN. After #{@max_pin_attempts} wrong tries in a row the profile
  refuses every try, right or wrong, for #{@pin_lockout_minutes} minutes,
  which keeps a 4-digit PIN from being guessed. A right PIN resets the count.
  """
  @spec check_pin(Profile.t(), term()) ::
          {:ok, Profile.t()}
          | {:error, :no_pin | {:wrong_pin, non_neg_integer()} | {:locked_out, DateTime.t()}}
  def check_pin(%Profile{pin_hash: nil}, _pin), do: {:error, :no_pin}

  def check_pin(%Profile{} = profile, pin) do
    now = DateTime.utc_now(:second)

    cond do
      profile.pin_locked_until && DateTime.after?(profile.pin_locked_until, now) ->
        {:error, {:locked_out, profile.pin_locked_until}}

      Pin.verify(to_string(pin), profile.pin_hash) ->
        update_pin_fields(profile, %{pin_failed_attempts: 0, pin_locked_until: nil})

      true ->
        wrong_pin(profile, now)
    end
  end

  defp wrong_pin(profile, now) do
    # A lockout that has run out starts a fresh count.
    attempts = if(profile.pin_locked_until, do: 0, else: profile.pin_failed_attempts) + 1

    if attempts >= @max_pin_attempts do
      until = DateTime.shift(now, minute: @pin_lockout_minutes)
      {:ok, _} = update_pin_fields(profile, %{pin_failed_attempts: 0, pin_locked_until: until})
      {:error, {:locked_out, until}}
    else
      {:ok, _} = update_pin_fields(profile, %{pin_failed_attempts: attempts, pin_locked_until: nil})
      {:error, {:wrong_pin, @max_pin_attempts - attempts}}
    end
  end

  # Not logged: Ecto's debug log prints query parameters, and the hash is a secret.
  defp update_pin_fields(profile, fields), do: profile |> Ecto.Changeset.change(fields) |> Repo.update(log: false)

  @doc "The value the session keeps for a profile unlocked with its current PIN."
  @spec unlock_token(Profile.t()) :: String.t() | nil
  def unlock_token(%Profile{pin_hash: nil}), do: nil
  def unlock_token(%Profile{pin_hash: hash}), do: Pin.fingerprint(hash)

  @doc "The learner's levels as `%{skill_id => level}`."
  @spec skill_levels(Profile.t() | integer()) :: %{Skills.Skill.id() => Skills.level()}
  def skill_levels(%Profile{id: id}), do: skill_levels(id)

  def skill_levels(profile_id) when is_integer(profile_id) do
    from(s in ProfileSkill, where: s.profile_id == ^profile_id, select: {s.skill_id, s.level})
    |> Repo.all()
    |> Map.new()
  end
end
