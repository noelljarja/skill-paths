defmodule SkillPaths.CVTest do
  use ExUnit.Case, async: true

  import SkillPaths.Fixtures

  alias SkillPaths.CV
  alias SkillPaths.CV.Scan
  alias SkillPaths.CV.Text
  alias SkillPaths.Skills

  # Named in the fixture CV, directly or by alias ("Postgres", "REST APIs").
  @fixture_skills ["API", "AWS", "Django", "Docker", "FastAPI", "Flask", "Git", "GitHub Actions", "Kubernetes"] ++
                    ["Microservices", "PostgreSQL", "Python", "RabbitMQ", "React.js", "Redis", "REST API", "Terraform"]

  defp write(dir, name, content) do
    path = Path.join(dir, name)
    File.write!(path, content)
    path
  end

  defp levels(%{skills: skills}), do: Map.new(skills, &{Skills.name(&1.skill_id), &1.level})

  describe "extract_text/1" do
    test "reads a .docx made by Word, in-process" do
      assert {:ok, text} = CV.extract_text(cv_fixture("docx"))
      assert text =~ "Alex Example\nSenior Backend Engineer"
      assert text =~ "Python (expert)"
    end

    @tag :pdftotext
    test "reads a PDF with pdftotext, keeping lines in order" do
      assert {:ok, text} = CV.extract_text(cv_fixture("pdf"))
      assert text =~ "Alex Example\nSenior Backend Engineer"
      assert text =~ "Built REST APIs in Flask"
      # Word spacing survives (Poppler 26's -raw mode dropped it: "GitHubActions").
      assert text =~ "Backend engineer with 7 years of experience"
      assert text =~ "Set up CI with GitHub Actions"
    end

    @tag :pdftotext
    test "the PDF and the .docx of the same CV give the same offline scan" do
      # Evidence snippets may differ where the PDF wraps a line ("basic\nReact").
      summary = fn ext ->
        {:ok, text} = CV.extract_text(cv_fixture(ext))
        scan = CV.scan(text)
        {scan.name, scan.years_experience, Enum.map(scan.skills, &{&1.skill_id, &1.level})}
      end

      assert summary.("pdf") == summary.("docx")
    end

    test "normalize/1 turns layout columns into lines and tidies whitespace" do
      raw = "Skills        Experience\r\nPython, Go      Example Corp\f\n\n\n\nEnd\t\tof\x07 page  "
      assert Text.normalize(raw) == "Skills\nExperience\nPython, Go\nExample Corp\nEnd of page"
    end

    @tag :antiword
    test "reads an old Word .doc with antiword" do
      assert {:ok, text} = CV.extract_text(cv_fixture("doc"))
      assert text =~ "Alex Example"
      assert text =~ "Set up CI with GitHub Actions"
    end

    @tag :tmp_dir
    test "detects the format from the content, not the file name", %{tmp_dir: dir} do
      path = write(dir, "renamed.pdf", docx_binary(["Kotlin &amp; Java"]))
      assert {:ok, "Kotlin & Java"} = CV.extract_text(path)
    end

    @tag :tmp_dir
    test "turns Word paragraphs, breaks, tabs and entities into plain text", %{tmp_dir: dir} do
      extra = ~s(<w:p><w:r><w:t>Go</w:t><w:tab/><w:t>Rust</w:t><w:br/><w:t>&#x2713; &lt;done&gt;</w:t></w:r></w:p>)
      path = write(dir, "cv.docx", docx_binary(["One", "Two"], extra))
      assert {:ok, "One\nTwo\nGo Rust\n✓ <done>"} = CV.extract_text(path)
    end

    @tag :tmp_dir
    test "rejects other files with a reason", %{tmp_dir: dir} do
      assert {:error, :unsupported_format} = CV.extract_text(write(dir, "cv.pdf", "just some text"))

      {:ok, {_, zip}} = :zip.create(~c"x.zip", [{~c"notes.txt", "hi"}], [:memory])
      assert {:error, :not_word} = CV.extract_text(write(dir, "cv.docx", zip))

      assert {:error, :no_text} = CV.extract_text(write(dir, "empty.docx", docx_binary([" "])))
      assert {:error, :unreadable} = CV.extract_text(write(dir, "broken.docx", "PK" <> <<3, 4>> <> "garbage"))
    end

    @tag :tmp_dir
    @tag :pdftotext
    test "a damaged PDF is reported as unreadable", %{tmp_dir: dir} do
      assert {:error, :unreadable} = CV.extract_text(write(dir, "cv.pdf", "%PDF-1.7\nnot really a pdf"))
    end

    test "every reason has a message for the learner" do
      for reason <- [
            :unsupported_format,
            :not_word,
            :too_large,
            :no_text,
            :protected,
            :unreadable,
            :timeout,
            {:tool_missing, :pdftotext},
            {:tool_missing, :antiword}
          ] do
        assert CV.describe_error(reason) =~ ~r/\w+/
      end
    end
  end

  describe "scan/1 (offline)" do
    test "finds the named skills, the name and the years in the fixture CV" do
      {:ok, text} = CV.extract_text(cv_fixture("docx"))
      scan = CV.scan(text)

      assert scan.name == "Alex Example"
      assert scan.years_experience == 7
      assert scan |> levels() |> Map.keys() |> Enum.sort() == Enum.sort(@fixture_skills)
      assert %{"Python" => 5, "React.js" => 2} = levels(scan)
    end

    test "rates each skill from its own list item, not the whole line" do
      levels = levels(CV.scan("Skills: Python (expert), Django, basic React, familiar with Docker"))
      assert levels == %{"Python" => 5, "Django" => 2, "React.js" => 2, "Docker" => 1}
    end

    test "years and seniority words raise the level; repeated mentions count" do
      text = "Senior Kotlin developer. 3 years of Java. Redis here. Redis there. Redis again."
      assert %{"Kotlin" => 4, "Java" => 3, "Redis" => 3} = levels(CV.scan(text))
    end

    test "matches whole words, aliases and plurals only" do
      levels = levels(CV.scan("JavaScript and MySQL. Built REST APIs with Postgres on K8s."))

      assert levels |> Map.keys() |> Enum.sort() ==
               Enum.sort(["JavaScript", "MySQL", "REST API", "API", "PostgreSQL", "Kubernetes"])
    end

    test "everyday words and phone labels aren't skills" do
      text = "Mobile: +1 555 010 0199. I designed agile processes and enjoy design."
      assert CV.scan(text).skills == []
      assert "Mobile" in Map.keys(levels(CV.scan("Built Mobile apps for iOS")))
    end

    test "skips a 'Curriculum Vitae' title when looking for the name" do
      assert CV.scan("Curriculum Vitae\nMaria José Núñez\nData engineer").name == "Maria José Núñez"
      assert CV.scan("10 years building things").name == nil
    end

    test "every alias points at a skill in the graph" do
      for name <- Scan.alias_targets(), do: assert(Skills.find_by_name(name), "#{name} is not a graph skill")
    end
  end

  describe "redact/1" do
    test "removes email addresses and phone numbers but keeps dates" do
      text =
        "alex.ex+cv@mail.example.org · +49 (170) 123-4567 · 0170/1234567\nExample Corp 01/2018 - 12/2021, 2014 - 2018"

      assert CV.redact(text) == "[email] · [phone] · [phone]\nExample Corp 01/2018 - 12/2021, 2014 - 2018"
    end
  end
end
