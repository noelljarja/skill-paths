defmodule SkillPaths.GitHub.Scan do
  @moduledoc """
  Reading GitHub without AI: skills from the languages, dependencies and
  topics of a user's public repos, and skills their descriptions and bio
  name. Nothing is sent to an AI provider.

  Levels are rough, from how widely something is used:

    * a language in 6+ repos making up 30%+ of recent code is 4 (advanced);
      in 3+ repos or 15%+ of recent code, 3; otherwise 2;
    * a dependency, topic or mention in a description is 3 when it's on 3+
      repos, otherwise 2;
    * skills the bio rates ("senior Python developer") keep that rating.

  Nothing goes above 4: code alone can't show expert level. A language only
  counts for a repo when it's the repo's main language or 5%+ of its code,
  so a stray build script doesn't make someone a Bash developer.
  """

  alias SkillPaths.CV
  alias SkillPaths.GitHub
  alias SkillPaths.GitHub.Signals
  alias SkillPaths.Skills
  alias SkillPaths.Skills.Terms

  @max_level 4
  @min_repo_share 0.05

  @doc "Name, years (if the bio says) and skills found in the fetched data."
  @spec read(GitHub.data()) :: CV.Scan.t()
  def read(%{repos: repos} = data) do
    bio = CV.Scan.read(data.bio || "")

    skills =
      (languages(repos) ++ dependencies(repos) ++ topics(repos) ++ descriptions(repos) ++ bio_skills(bio))
      |> Enum.group_by(& &1.skill_id)
      |> Enum.map(fn {_id, found} -> Enum.max_by(found, & &1.level) end)
      |> Enum.map(&%{&1 | level: min(&1.level, @max_level)})
      |> Enum.sort_by(&{-&1.level, String.downcase(Skills.name(&1.skill_id))})

    %{name: data.name || data.login, years_experience: bio.years_experience, skills: skills}
  end

  # --- languages -------------------------------------------------------------

  defp languages(repos) do
    total_bytes = repos |> Enum.flat_map(&Map.values(&1.languages)) |> Enum.sum()

    repos
    |> Enum.flat_map(fn repo -> Enum.map(repo_skills(repo), &{&1, repo}) end)
    |> Enum.group_by(fn {skill, _repo} -> skill end, fn {_skill, repo} -> repo end)
    |> Enum.map(fn {skill, used_in} ->
      count = length(Enum.uniq_by(used_in, & &1.name))
      share = if total_bytes > 0, do: skill_bytes(repos, skill) / total_bytes, else: 0.0

      level =
        cond do
          count >= 6 and share >= 0.30 -> 4
          count >= 3 or share >= 0.15 -> 3
          true -> 2
        end

      found(skill, level, language_evidence(count, length(repos), share))
    end)
    |> Enum.reject(&is_nil/1)
  end

  # Graph skills from the languages that count for this repo.
  defp repo_skills(repo) do
    repo_bytes = repo.languages |> Map.values() |> Enum.sum() |> max(1)

    counted =
      Enum.filter(Map.keys(repo.languages), fn language ->
        language == repo.language or repo.languages[language] / repo_bytes >= @min_repo_share
      end)

    [repo.language | counted]
    |> Enum.reject(&is_nil/1)
    |> Enum.map(&Signals.language/1)
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
  end

  defp skill_bytes(repos, skill) do
    for repo <- repos, {language, bytes} <- repo.languages, Signals.language(language) == skill, reduce: 0 do
      sum -> sum + bytes
    end
  end

  defp language_evidence(count, total, share) when share >= 0.01 do
    "Used in #{count} of #{total} public repos (#{round(share * 100)}% of recent code)"
  end

  defp language_evidence(count, total, _share), do: "Used in #{count} of #{total} public repos"

  # --- dependencies, topics, descriptions ------------------------------------

  defp dependencies(repos) do
    repos
    |> Enum.flat_map(fn repo ->
      for {file, content} <- repo.manifests, skill <- Signals.manifest(file, content), do: {skill, {repo.name, file}}
    end)
    |> grouped(fn skill, sources ->
      repos = sources |> Enum.map(&elem(&1, 0)) |> Enum.uniq()
      files = sources |> Enum.map(&elem(&1, 1)) |> Enum.uniq() |> Enum.join(", ")
      found(skill, if(length(repos) >= 3, do: 3, else: 2), "Dependency in #{files} of #{names(repos)}")
    end)
  end

  defp topics(repos) do
    repos
    |> Enum.flat_map(fn repo ->
      for topic <- repo.topics, id = Terms.lookup(topic), id != nil, do: {Skills.name(id), repo.name}
    end)
    |> grouped(fn skill, repo_names -> found(skill, spread(repo_names), "Topic on #{names(Enum.uniq(repo_names))}") end)
  end

  defp descriptions(repos) do
    repos
    |> Enum.filter(& &1.description)
    |> Enum.flat_map(fn repo ->
      for %{skill_id: id} <- CV.Scan.read(repo.description).skills, do: {Skills.name(id), repo.name}
    end)
    |> grouped(fn skill, repo_names ->
      found(skill, spread(repo_names), "Named in the description of #{names(Enum.uniq(repo_names))}")
    end)
  end

  # Seen across 3+ repos suggests real use, not a one-off.
  defp spread(repo_names), do: if(length(Enum.uniq(repo_names)) >= 3, do: 3, else: 2)

  defp bio_skills(%{skills: skills}), do: Enum.map(skills, &%{&1 | evidence: "Your GitHub bio: “#{&1.evidence}”"})

  defp grouped(pairs, fun) do
    pairs
    |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
    |> Enum.map(fn {skill, sources} -> fun.(skill, sources) end)
    |> Enum.reject(&is_nil/1)
  end

  defp names([one]), do: one
  defp names([one, two]), do: "#{one} and #{two}"
  defp names([one, two, three]), do: "#{one}, #{two} and #{three}"
  defp names([one, two | rest]), do: "#{one}, #{two} and #{length(rest)} more"

  defp found(skill_name, level, evidence) do
    case Skills.find_by_name(skill_name) do
      %Skills.Skill{id: id} -> %{skill_id: id, level: level, evidence: evidence}
      nil -> nil
    end
  end
end
