defmodule SkillPaths.LLM.JSONOutputTest do
  use ExUnit.Case, async: true

  alias SkillPaths.LLM.JSONOutput

  test "decodes a plain JSON object" do
    assert {:ok, %{"a" => 1}} = JSONOutput.decode(~s({"a": 1}))
  end

  test "decodes JSON inside a Markdown fence" do
    assert {:ok, %{"a" => 1}} = JSONOutput.decode("Here you go:\n```json\n{\"a\": 1}\n```\nEnjoy!")
  end

  test "decodes JSON surrounded by prose" do
    assert {:ok, %{"skills" => []}} = JSONOutput.decode(~s(Sure! {"skills": []} Hope that helps.))
  end

  test "rejects text without a JSON object" do
    assert {:error, {:invalid_output, _}} = JSONOutput.decode("I can't help with that.")
    assert {:error, {:invalid_output, _}} = JSONOutput.decode("[1, 2, 3]")
  end
end
