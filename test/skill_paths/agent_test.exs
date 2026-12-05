defmodule SkillPaths.AgentTest do
  use SkillPaths.DataCase, async: false

  import SkillPaths.Fixtures

  alias SkillPaths.Agent.CVReader
  alias SkillPaths.Agent.GitHubReader
  alias SkillPaths.Agent.GoalInterpreter
  alias SkillPaths.Agent.PathEnricher
  alias SkillPaths.Agent.ProgressCoach
  alias SkillPaths.Agent.Result
  alias SkillPaths.GitHub
  alias SkillPaths.GitHubStub
  alias SkillPaths.Goals
  alias SkillPaths.LLM.Health
  alias SkillPaths.LLM.TestAdapter
  alias SkillPaths.Planner
  alias SkillPaths.Profiles

  @moduletag :capture_log

  setup do
    health = start_supervised!({Health, name: nil, broadcast: false})
    profile = profile_fixture(goal_text: "Build a RAG chatbot for customer support")
    %{opts: [health: health, timeout_ms: 200], profile: Profiles.get_profile!(profile.id)}
  end

  defp replying(json), do: [TestAdapter.provider(:mock, fn _messages -> {:ok, Jason.encode!(json)} end)]

  describe "GoalInterpreter" do
    test "uses graph skills from the LLM answer", %{opts: opts, profile: profile} do
      answer = %{
        "summary" => "Needs Python and RAG.",
        "skills" => [
          %{"skill_id" => id("Python"), "level" => 4, "reason" => "Main language"},
          %{"skill_id" => "#{id("RAG")}", "level" => 3.0, "reason" => "Core technique"},
          %{"name" => "LangChain", "level" => 3}
        ]
      }

      result = GoalInterpreter.suggest(profile, [providers: replying(answer)] ++ opts)

      assert %Result{source: :llm, provider: "Mock"} = result
      assert Enum.map(result.value.suggestions, & &1.skill_id) == [id("Python"), id("RAG"), id("LangChain")]
      assert Result.explain(result) == "Written by Mock"
    end

    test "rejects an answer made mostly of skills outside the graph", %{opts: opts, profile: profile} do
      answer = %{
        "skills" => [
          %{"skill_id" => 999_001, "level" => 3},
          %{"skill_id" => 999_002, "level" => 3},
          %{"skill_id" => id("Python"), "level" => 3}
        ]
      }

      result = GoalInterpreter.suggest(profile, [providers: replying(answer)] ++ opts)

      assert result.source == :offline
      assert [%{outcome: {:error, {:invalid_output, "mostly skills outside the graph"}}}] = result.attempts
      # The offline matcher still answers: "RAG chatbot" → AI Engineer template.
      assert result.value.template.key == "ai_engineer"
      assert Result.explain(result) =~ "Offline result, because every AI provider failed"
    end

    test "with no provider configured it answers offline", %{opts: opts, profile: profile} do
      result = GoalInterpreter.suggest(profile, [providers: []] ++ opts)
      assert %Result{source: :offline, attempts: []} = result
      assert result.value.suggestions != []
      assert Result.explain(result) =~ "no AI provider is configured"
    end
  end

  describe "PathEnricher" do
    setup %{profile: profile} do
      {:ok, _} = Goals.put_manual_target(profile, id("React.js"), 3)
      {:ok, path} = Planner.build_path(profile)
      %{path: path}
    end

    test "writes LLM content into open steps and records the provider", %{opts: opts, profile: profile, path: path} do
      answer = %{
        "steps" => [
          %{
            "skill_id" => id("React.js"),
            "summary" => "Learn hooks.",
            "project" => "A chat UI",
            "resources" => ["react.dev"],
            "est_hours" => 25
          },
          %{"skill_id" => id("Docker"), "summary" => "Not in this path", "project" => "ignored"}
        ]
      }

      result = PathEnricher.enrich(profile, path, [providers: replying(answer)] ++ opts)

      assert %Result{source: :llm, value: path} = result
      assert path.generated_by == "Mock"
      react = Enum.find(path.steps, &(&1.skill_id == id("React.js")))
      assert %{summary: "Learn hooks.", project: "A chat UI", resources: ["react.dev"], est_hours: 25} = react
      # JavaScript wasn't in the answer, so it keeps its offline text.
      assert Enum.find(path.steps, &(&1.skill_id == id("JavaScript"))).summary =~ "foundation"
    end

    test "keeps offline text and records why when providers fail", %{opts: opts, profile: profile, path: path} do
      providers = [TestAdapter.provider(:down, fn _ -> {:error, {:http_error, 503}} end)]
      result = PathEnricher.enrich(profile, path, [providers: providers] ++ opts)

      assert %Result{source: :offline, value: path} = result
      assert path.generated_by == "offline"
      assert path.llm_notes == "Down returned HTTP 503"
    end
  end

  describe "ProgressCoach" do
    setup %{profile: profile} do
      {:ok, _} = Goals.put_manual_target(profile, id("Docker"), 2)
      {:ok, %{steps: [step]}} = Planner.build_path(profile)
      %{step: step}
    end

    test "returns the LLM verdict", %{opts: opts, profile: profile, step: step} do
      answer = %{"verdict" => "not_yet", "feedback" => "Try compose next.", "next_focus" => "Volumes"}
      result = ProgressCoach.assess(profile, step, "ran hello-world", [providers: replying(answer)] ++ opts)

      assert %Result{source: :llm, value: %{verdict: :not_yet, next_focus: "Volumes"}} = result
    end

    test "offline, a detailed note is judged ready and a thin one is not", %{opts: opts, profile: profile, step: step} do
      thin = ProgressCoach.assess(profile, step, "done", [providers: []] ++ opts)
      assert thin.value.verdict == :not_yet

      detailed = "I containerised my Flask app, wrote a Dockerfile with a multi-stage build and ran it with volumes"
      assert ProgressCoach.assess(profile, step, detailed, [providers: []] ++ opts).value.verdict == :ready
    end
  end

  describe "CVReader" do
    @cv "Alex Example
alex@example.com | +1 555 010 0199
Senior engineer, 7 years of experience. Python (expert), Flask."

    test "returns graph skills, name and years from the LLM, and never sends contact details", %{opts: opts} do
      test_pid = self()

      provider =
        TestAdapter.provider(:mock, fn [_system, %{content: prompt}] ->
          send(test_pid, {:prompt, prompt})

          {:ok,
           Jason.encode!(%{
             "name" => "Alex Example",
             "years_experience" => 7.0,
             "skills" => [
               %{"skill_id" => id("Python"), "level" => 5, "evidence" => "Python (expert)"},
               %{"name" => "REST API", "level" => 3, "evidence" => "Built REST services in Flask"},
               %{"skill_id" => id("Flask"), "level" => 9}
             ]
           })}
        end)

      result = CVReader.read(@cv, [providers: [provider]] ++ opts)

      assert %Result{source: :llm, value: value} = result
      assert %{name: "Alex Example", years_experience: 7} = value
      assert [%{skill_id: python, level: 5}, %{skill_id: rest, level: 3}] = value.skills
      assert {python, rest} == {id("Python"), id("REST API")}

      assert_received {:prompt, prompt}
      assert prompt =~ "[email] | [phone]"
      refute prompt =~ "alex@example.com"
      refute prompt =~ "555 010"
    end

    test "rejects an answer of mostly unknown skills and falls back to the offline scan", %{opts: opts} do
      bogus = %{"skills" => [%{"skill_id" => 9999, "level" => 3}, %{"name" => "Cobol", "level" => 2}]}
      result = CVReader.read(@cv, [providers: replying(bogus)] ++ opts)

      assert %Result{source: :offline, attempts: [%{outcome: {:error, {:invalid_output, _}}}]} = result
      assert %{name: "Alex Example", years_experience: 7} = result.value
      assert id("Python") in Enum.map(result.value.skills, & &1.skill_id)
    end

    test "with no provider it is the offline scan", %{opts: opts} do
      assert %Result{source: :offline, attempts: []} = CVReader.read(@cv, [providers: []] ++ opts)
    end
  end

  describe "GitHubReader" do
    setup do
      GitHubStub.stub()
      {:ok, data} = GitHub.fetch("https://github.com/octo-dev", readmes: true)
      %{data: data}
    end

    test "sends repos, READMEs and the offline findings; keeps only graph skills", %{opts: opts, data: data} do
      test_pid = self()

      provider =
        TestAdapter.provider(:mock, fn [_system, %{content: prompt}] ->
          send(test_pid, {:prompt, prompt})

          {:ok,
           Jason.encode!(%{
             "name" => nil,
             "years_experience" => 6,
             "skills" => [
               %{"skill_id" => id("Python"), "level" => 4, "evidence" => "shop-api"},
               %{"skill_id" => id("Redis"), "level" => 2, "evidence" => "shop-api README"},
               %{"name" => "Cobol", "level" => 3}
             ]
           })}
        end)

      result = GitHubReader.read(data, [providers: [provider]] ++ opts)

      assert %Result{source: :llm, value: value} = result
      # The model gave no name, so the GitHub one is kept.
      assert %{name: "Octo Dev", years_experience: 6} = value
      assert Enum.map(value.skills, &{&1.skill_id, &1.level}) == [{id("Python"), 4}, {id("Redis"), 2}]

      assert_received {:prompt, prompt}
      assert prompt =~ "## shop-api (12 stars, last push 2026-11-30)"
      assert prompt =~ "Languages: Python 99%, Dockerfile 1%, Shell 0%"
      assert prompt =~ "Manifests: requirements.txt (uses FastAPI, REST API, PostgreSQL)"
      assert prompt =~ "Docker Compose with PostgreSQL and Redis"
      assert prompt =~ "#{id("TypeScript")}: TypeScript (Used in 1 of 2 public repos"
      # Contact details in the bio are removed before the AI sees them.
      assert prompt =~ "[email]"
      refute prompt =~ "octo@example.com"
    end

    test "falls back to reading without AI when no provider answers", %{opts: opts, data: data} do
      assert %Result{source: :offline, value: value} = GitHubReader.read(data, [providers: []] ++ opts)
      assert value == GitHub.scan(data)
    end
  end
end
