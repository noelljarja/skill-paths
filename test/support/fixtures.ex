defmodule SkillPaths.Fixtures do
  @moduledoc "Test data helpers."

  alias SkillPaths.Profiles
  alias SkillPaths.Skills

  @doc "Graph id of a skill by name, so tests read as `id(\"React.js\")`."
  def id(name), do: Skills.find_by_name(name).id

  def profile_fixture(attrs \\ %{}) do
    {:ok, profile} =
      attrs
      |> Enum.into(%{name: "Ada", years_experience: 3, goal_type: :role, goal_text: "Frontend developer"})
      |> Profiles.create_profile()

    profile
  end

  @doc "Gives the profile `skills`, a list of `{name, level}`."
  def with_skills(profile, skills) do
    for {name, level} <- skills, do: {:ok, _} = Profiles.put_skill(profile, %{skill_id: id(name), level: level})
    profile
  end
end
