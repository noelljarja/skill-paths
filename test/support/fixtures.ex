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

  @doc "Path to a CV fixture made in Word (the same fictional CV as .pdf, .docx and .doc)."
  def cv_fixture(ext), do: Path.expand("fixtures/cv/cv.#{ext}", __DIR__)

  @doc "A minimal .docx (zip of word/document.xml) with one paragraph per line."
  def docx_binary(lines, extra_xml \\ "") do
    paragraphs = Enum.map_join(lines, &"<w:p><w:r><w:t>#{&1}</w:t></w:r></w:p>")

    xml =
      ~s(<?xml version="1.0" encoding="UTF-8"?><w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>) <>
        paragraphs <> extra_xml <> "</w:body></w:document>"

    {:ok, {_name, binary}} = :zip.create(~c"cv.docx", [{~c"word/document.xml", xml}], [:memory])
    binary
  end
end
