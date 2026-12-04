defmodule SkillPaths.PlannerTest do
  use SkillPaths.DataCase, async: false

  import SkillPaths.Fixtures

  alias SkillPaths.Goals
  alias SkillPaths.Paths
  alias SkillPaths.Planner
  alias SkillPaths.Profiles
  alias SkillPaths.Progress
  alias SkillPaths.Skills

  defp step_names(path), do: Enum.map(path.steps, &Skills.name(&1.skill_id))

  setup do
    profile = with_skills(profile_fixture(), [{"HTML", 3}])
    {:ok, _} = Goals.put_manual_target(profile, id("React.js"), 3)
    {:ok, _} = Goals.put_manual_target(profile, id("HTML"), 3)
    %{profile: profile}
  end

  test "build_path creates one ordered step per gap", %{profile: profile} do
    {:ok, path} = Planner.build_path(profile)

    assert path.version == 1
    assert path.generated_by == "offline"
    assert step_names(path) == ["JavaScript", "React.js"]
    assert Enum.all?(path.steps, &(&1.est_hours > 0))
  end

  test "completing a step raises the skill and names the next step", %{profile: profile} do
    {:ok, path} = Planner.build_path(profile)
    [js_step, react_step] = path.steps

    {:ok, %{step: done, next: next, path: path}} = Progress.complete_step(js_step, "Did the MDN JS guide")

    assert done.status == :done
    assert done.evidence == "Did the MDN JS guide"
    assert next.id == react_step.id
    assert Profiles.skill_levels(profile)[id("JavaScript")] == 2
    assert Paths.progress(path).done == 1

    assert {:error, :already_done} = Progress.complete_step(done, nil)
  end

  test "completing the last step leaves no next step", %{profile: profile} do
    {:ok, path} = Planner.build_path(profile)
    for step <- path.steps, do: {:ok, _} = Progress.complete_step(step, nil)

    path = Paths.get_active_path(profile.id)
    assert Paths.next_step(path) == nil
    assert Paths.progress(path).percent == 100
  end

  describe "replanning" do
    test "preview shows added, changed and removed steps without saving", %{profile: profile} do
      {:ok, path} = Planner.build_path(profile)
      [js_step, react_step] = path.steps
      {:ok, _} = Progress.complete_step(js_step, nil)

      # The goal changes: React deeper, Docker new, and the learner already knows enough JS.
      {:ok, _} = Goals.put_manual_target(profile, id("React.js"), 4)
      {:ok, _} = Goals.put_manual_target(profile, id("Docker"), 2)

      diff = Planner.preview_replan(profile)

      assert [%{id: done_id}] = diff.done
      assert done_id == js_step.id
      assert [{%{id: changed_id}, %{required: 4}}] = diff.changed
      assert changed_id == react_step.id
      assert Enum.map(diff.added, &Skills.name(&1.skill_id)) == ["Docker"]
      assert diff.removed == []
      assert Planner.changes?(diff)
      assert Paths.count_versions(profile.id) == 1
    end

    test "steps no longer needed are removed", %{profile: profile} do
      {:ok, _} = Planner.build_path(profile)
      :ok = Goals.set_excluded(profile, id("React.js"), true)

      diff = Planner.preview_replan(profile)
      assert diff.removed |> Enum.map(&Skills.name(&1.skill_id)) |> Enum.sort() == ["JavaScript", "React.js"]
    end

    test "apply saves a new version that keeps completed work", %{profile: profile} do
      {:ok, path} = Planner.build_path(profile)
      {:ok, _} = Progress.complete_step(hd(path.steps), "learned it")
      {:ok, _} = Goals.put_manual_target(profile, id("Docker"), 2)

      {:ok, new_path} = Planner.apply_replan(profile)

      assert new_path.version == 2
      assert step_names(new_path) == ["JavaScript", "Docker", "React.js"]
      assert [%{status: :done, evidence: "learned it"} | _] = new_path.steps
      assert Paths.get_active_path(profile.id).id == new_path.id
      refute Planner.changes?(Planner.preview_replan(profile))
    end
  end
end
