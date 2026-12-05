defmodule SkillPaths.CV.Scan do
  @moduledoc """
  Offline CV reading: no AI, nothing leaves the server.

  It finds skills the CV *names*, by their name in the graph or a common
  alias ("Postgres" for PostgreSQL, "K8s" for Kubernetes), and guesses each
  level from the words in the same list item or clause ("Python (expert)",
  "5 years of Python", "basic React"). It can't infer skills from described
  work the way AI reading can ("built our payment backend" names no skill),
  so the UI presents it as the less accurate option.
  """

  alias SkillPaths.Skills

  @type found :: %{skill_id: Skills.Skill.id(), level: Skills.level(), evidence: String.t()}
  @type t :: %{name: String.t() | nil, years_experience: non_neg_integer() | nil, skills: [found()]}

  # Other ways CVs name a graph skill. Matched case-sensitively, so "Node"
  # counts but "node" (as in "leaf node") doesn't.
  @aliases %{
    ".NET" => ["ASP.NET", "dotnet"],
    "AI" => ["Artificial Intelligence"],
    "AWS" => ["Amazon Web Services"],
    "AWS Lambda" => ["Lambda"],
    "AWS S3" => ["S3"],
    "CSS" => ["CSS3", "SCSS", "Sass"],
    "Express.js" => ["Express", "ExpressJS"],
    "GitHub Copilot" => ["Copilot"],
    "Google Cloud" => ["GCP"],
    "HTML" => ["HTML5"],
    "JavaScript" => ["JS", "ES6"],
    "Kubernetes" => ["K8s", "k8s"],
    "Linux" => ["Ubuntu", "Debian", "RHEL"],
    "Machine Learning" => ["ML", "PyTorch", "TensorFlow", "scikit-learn"],
    "Microservices" => ["Microservice", "microservice"],
    "Microsoft Power BI" => ["Power BI", "PowerBI"],
    "Microsoft Power Platform" => ["Power Platform", "Power Apps", "PowerApps", "Power Automate"],
    "MS 365" => ["Microsoft 365", "Office 365", "O365"],
    "MSSQL" => ["SQL Server", "T-SQL"],
    "Nest.js" => ["NestJS"],
    "Next.js" => ["NextJS"],
    "Node.js" => ["Node", "NodeJS"],
    "OpenAI API" => ["OpenAI"],
    "PostgreSQL" => ["Postgres"],
    "QA" => ["Quality Assurance", "quality assurance"],
    "RAG" => ["Retrieval-Augmented Generation", "retrieval-augmented generation"],
    "React.js" => ["React", "ReactJS"],
    "REST API" => ["REST", "RESTful"],
    "Vue.js" => ["Vue", "VueJS"],
    "iOS" => ["Swift", "SwiftUI"]
  }

  # Graph names that are also everyday words: only their usual spelling counts
  # ("Agile", not "agile"; "Design", not "designed").
  @exact_case ~w(AI Agile Bash Dart Design Flask Jest Mobile Oracle)

  # "Mobile: +1 555…" is a phone number, not the Mobile skill.
  @not_followed_by %{"Mobile" => ~S"\s*(?:phone|number|no\b|[:.]?\s*[+(\d\[])"}

  # A list item or clause: what a level hint like "expert" belongs to.
  @segment_break ~r/[,;|\n]|•|·|\.\s/

  @doc "Reads name, years of experience and named skills from CV text."
  @spec read(String.t()) :: t()
  def read(text) do
    %{name: name(text), years_experience: years_experience(text), skills: skills(text)}
  end

  @doc "Other names for graph skills: `%{graph_name => [alias]}`."
  @spec aliases() :: %{String.t() => [String.t()]}
  def aliases, do: @aliases

  @doc "Every alias target, for tests: each must be a skill in the graph."
  def alias_targets, do: Map.keys(@aliases)

  defp skills(text) do
    found =
      for skill <- Skills.all(),
          matches = matches(skill.name, text),
          matches != [] do
        segments = Enum.map(matches, &segment(text, &1))
        %{skill_id: skill.id, level: level(segments), evidence: evidence(segments)}
      end

    Enum.sort_by(found, &{-&1.level, String.downcase(Skills.name(&1.skill_id))})
  end

  defp matches(name, text) do
    terms = [{name, if(name in @exact_case, do: "u", else: "iu")} | Enum.map(Map.get(@aliases, name, []), &{&1, "u"})]

    terms
    |> Enum.flat_map(fn {term, flags} ->
      Regex.scan(Regex.compile!(pattern(name, term), flags), text, return: :index)
    end)
    |> Enum.map(fn [match] -> match end)
    |> Enum.uniq()
  end

  # Whole words only ("Java" isn't in "JavaScript", "SQL" isn't in "MySQL"),
  # with an optional plural ("REST APIs").
  defp pattern(name, term) do
    plural = if Regex.match?(~r/[a-z]$/i, term), do: "s?", else: ""
    exclusion = Map.get(@not_followed_by, name, "")

    "(?<![\\w.#+])" <> Regex.escape(term) <> plural <> "(?![\\w#+]|\\.\\w)" <> lookahead_not(exclusion)
  end

  defp lookahead_not(""), do: ""
  defp lookahead_not(exclusion), do: "(?!" <> exclusion <> ")"

  defp segment(text, {start, length}) do
    before = text |> binary_part(0, start) |> then(&Regex.split(@segment_break, &1)) |> List.last()
    rest = binary_part(text, start + length, byte_size(text) - start - length)
    [after_match | _] = Regex.split(@segment_break, rest, parts: 2)
    String.trim(before <> binary_part(text, start, length) <> after_match)
  end

  # The strongest hint wins; with no hint, naming a skill often suggests use.
  defp level(segments) do
    case segments |> Enum.map(&hinted_level/1) |> Enum.reject(&is_nil/1) do
      [] when length(segments) >= 3 -> 3
      [] -> 2
      hinted -> Enum.max(hinted)
    end
  end

  defp hinted_level(segment) do
    years = years_in(segment)

    cond do
      segment =~ ~r/\bexpert\b/i -> 5
      segment =~ ~r/\b(?:advanced|senior|lead|architect|principal)\b/i or years >= 5 -> 4
      segment =~ ~r/\b(?:proficient|strong|extensive|solid|experienced|intermediate)\b/i or years >= 2 -> 3
      segment =~ ~r/\b(?:basic|beginner)\b/i -> 2
      segment =~ ~r/\b(?:familiar|exposure|awareness)\b/i -> 1
      true -> nil
    end
  end

  defp years_in(segment) do
    ~r/(\d{1,2})\+?\s*(?:years?|yrs?)\b/i
    |> Regex.scan(segment, capture: :all_but_first)
    |> Enum.map(fn [years] -> String.to_integer(years) end)
    |> Enum.max(fn -> 0 end)
  end

  defp evidence(segments) do
    segment = Enum.max_by(segments, &(hinted_level(&1) || 0))
    if String.length(segment) > 160, do: String.slice(segment, 0, 157) <> "…", else: segment
  end

  # The first short line of capitalised words, skipping a "Curriculum Vitae" title.
  defp name(text) do
    text
    |> String.split("\n", trim: true)
    |> Enum.take(5)
    |> Enum.find(fn line ->
      String.length(line) <= 60 and
        line =~ ~r/^\p{Lu}[\p{L}'’.-]*(?:\s+\p{Lu}[\p{L}'’.-]*){1,3}$/u and
        not (line =~ ~r/\b(?:curriculum|vitae|resume|résumé|cv)\b/iu)
    end)
  end

  defp years_experience(text) do
    ~r/(\d{1,2})\+?\s*(?:years?|yrs?)(?:\s+of)?(?:\s+[\w-]+){0,2}?\s+experience/i
    |> Regex.scan(text, capture: :all_but_first)
    |> Enum.map(fn [years] -> String.to_integer(years) end)
    |> Enum.filter(&(&1 <= 60))
    |> Enum.max(fn -> nil end)
  end
end
