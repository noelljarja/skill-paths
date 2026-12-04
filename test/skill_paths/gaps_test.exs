defmodule SkillPaths.GapsTest do
  use ExUnit.Case, async: true

  import SkillPaths.Fixtures, only: [id: 1]

  alias SkillPaths.Gaps
  alias SkillPaths.Gaps.Gap
  alias SkillPaths.Skills

  defp target(name, level, opts \\ []), do: Map.merge(%{skill_id: id(name), target_level: level}, Map.new(opts))
  defp names(gaps), do: Enum.map(gaps, &Skills.name(&1.skill_id))

  test "a target the learner already meets is not a gap" do
    gaps = Gaps.compute(%{id("Python") => 4}, [target("Python", 3), target("Docker", 2)])
    assert names(gaps) == ["Docker"]
  end

  test "partial knowledge counts: gap starts at the current level" do
    assert [%Gap{current: 2, required: 4}] = Gaps.compute(%{id("Python") => 2}, [target("Python", 4)])
  end

  test "a targeted skill pulls in its foundations, ordered first" do
    gaps = Gaps.compute(%{}, [target("Angular", 3)])

    assert names(gaps) == ["JavaScript", "TypeScript", "Angular"]
    assert %Gap{required: 2, reason: {:foundation_for, [angular]}} = hd(gaps)
    assert angular == id("Angular")
  end

  test "a foundation the learner already has at basic level is skipped" do
    gaps = Gaps.compute(%{id("JavaScript") => 3}, [target("React.js", 3)])
    assert names(gaps) == ["React.js"]
  end

  test "an explicit target wins over the foundation level" do
    gaps = Gaps.compute(%{}, [target("JavaScript", 4), target("React.js", 3)])
    assert [%Gap{required: 4, reason: :goal}, _react] = gaps
  end

  test "excluded targets drop out, and stop being pulled in as foundations" do
    targets = [target("React.js", 3), target("JavaScript", 3, excluded: true), target("Docker", 2, excluded: true)]
    assert names(Gaps.compute(%{}, targets)) == ["React.js"]
  end

  test "met lists targets already satisfied" do
    assert [%{skill_id: python}] = Gaps.met(%{id("Python") => 5}, [target("Python", 3), target("Docker", 2)])
    assert python == id("Python")
  end
end
