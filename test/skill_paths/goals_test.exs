defmodule SkillPaths.GoalsTest do
  use SkillPaths.DataCase, async: false

  import SkillPaths.Fixtures

  alias SkillPaths.Goals
  alias SkillPaths.Goals.Templates

  describe "offline_suggestions/1" do
    test "matches a template by keywords" do
      {template, suggestions} = Goals.offline_suggestions("I want to become a DevOps engineer")
      assert template.key == "devops"
      assert id("Kubernetes") in Enum.map(suggestions, & &1.skill_id)
    end

    test "adds skills the goal names directly, without false hits inside words" do
      {_template, suggestions} = Goals.offline_suggestions("Ship a side project with Terraform and C#")
      ids = Enum.map(suggestions, & &1.skill_id)

      assert id("Terraform") in ids
      assert id("C#") in ids
      # "Ship" contains no skill; "project" must not match "Project Management"
      refute id("Project Management") in ids
    end

    test "returns nothing for an unrelated goal" do
      assert {nil, []} = Goals.offline_suggestions("learn to bake bread")
    end
  end

  describe "apply_suggestions/3" do
    test "replaces earlier suggestions but keeps manual and excluded targets" do
      profile = profile_fixture()
      {:ok, _} = Goals.apply_suggestions(profile, Templates.get("frontend_react").skills, :template)

      {:ok, _} = Goals.put_manual_target(profile, id("Figma"), 2)
      :ok = Goals.set_excluded(profile, id("Jest"), true)

      {:ok, targets} = Goals.apply_suggestions(profile, Templates.get("devops").skills, :template)
      by_skill = Map.new(targets, &{&1.skill_id, &1})

      assert by_skill[id("Kubernetes")].source == :template
      assert by_skill[id("Figma")].source == :manual
      assert by_skill[id("Jest")].excluded
      # React was only in the old template, so it's gone
      refute Map.has_key?(by_skill, id("React.js"))
    end

    test "an excluded skill is not brought back by a new suggestion" do
      profile = profile_fixture()
      {:ok, _} = Goals.apply_suggestions(profile, [%{skill_id: id("Docker"), target_level: 3}], :llm)
      :ok = Goals.set_excluded(profile, id("Docker"), true)

      {:ok, [docker]} = Goals.apply_suggestions(profile, [%{skill_id: id("Docker"), target_level: 4}], :llm)
      assert docker.excluded
      assert docker.target_level == 3
    end
  end

  test "templates only reference skills in the graph" do
    for template <- Templates.all(), skill <- template.skills do
      assert SkillPaths.Skills.exists?(skill.skill_id)
    end
  end
end
