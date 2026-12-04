defmodule SkillPaths.SkillsTest do
  use ExUnit.Case, async: true

  import SkillPaths.Fixtures, only: [id: 1]

  alias SkillPaths.Skills

  test "loads the whole graph from skills.json" do
    assert length(Skills.all()) == 100
    assert Skills.get(id("TypeScript")).parent_id == id("JavaScript")
  end

  test "ancestors are nearest first" do
    assert Enum.map(Skills.ancestors(id("Azure DevOps")), & &1.name) == ["Azure", "DevOps"]
    assert Skills.ancestors(id("Python")) == []
  end

  test "sort_by_prerequisites puts parents first and keeps families together" do
    ids = Enum.map(["Angular", "Python", "JavaScript", "TypeScript"], &id/1)

    assert ids |> Skills.sort_by_prerequisites() |> Enum.map(&Skills.name/1) ==
             ["JavaScript", "TypeScript", "Angular", "Python"]
  end

  test "search ranks prefix matches first" do
    assert ["JSON", "Express.js", "Nest.js" | _] = "js" |> Skills.search() |> Enum.map(& &1.name)
    assert ["React Native", "React.js" | _] = "rea" |> Skills.search() |> Enum.map(& &1.name)
    assert ["TypeScript"] = "types" |> Skills.search() |> Enum.map(& &1.name)
    assert Skills.search("  ") == []
  end

  test "validate_skill rejects ids outside the graph" do
    changeset =
      {%{}, %{skill_id: :integer}}
      |> Ecto.Changeset.cast(%{skill_id: 999_999}, [:skill_id])
      |> Skills.validate_skill(:skill_id)

    assert {"is not in the skill graph", _} = changeset.errors[:skill_id]
  end
end
