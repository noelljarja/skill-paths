defmodule SkillPaths.JobsTest do
  # The job cache is one shared table, so these tests don't run concurrently.
  use SkillPaths.DataCase, async: false

  import SkillPaths.Fixtures

  alias SkillPaths.Jobs
  alias SkillPaths.Jobs.Cache
  alias SkillPaths.Jobs.Job
  alias SkillPaths.Jobs.Match
  alias SkillPaths.Jobs.Sources
  alias SkillPaths.JobsStub
  alias SkillPaths.Paths.LearningPath
  alias SkillPaths.Paths.PathStep

  setup do
    Cache.clear()
    :ok
  end

  describe "sources" do
    setup do
      JobsStub.stub()
      :ok
    end

    test "Remotive keeps only worldwide jobs and turns HTML into plain skills" do
      {:ok, jobs} = Sources.fetch({:remotive, :all}, [])

      assert ["Senior React Developer", "Accountant"] = Enum.map(jobs, & &1.title)
      [react | _] = jobs
      assert react.id == "remotive:101"
      assert react.url == "https://remotive.com/remote-jobs/software-dev/senior-react-developer-101"
      assert react.salary == "$70k - $90k"
      assert %DateTime{} = react.published_at
      assert id("React.js") in react.title_skill_ids
      assert Enum.all?(~w(React.js JavaScript TypeScript), &(id(&1) in react.skill_ids))
    end

    test "Jobicy drops expired jobs and formats the salary" do
      {:ok, [job]} = Sources.fetch({:jobicy, ["React", "JavaScript"]}, [])

      assert_received {:jobs, "jobicy.com", query}
      assert query =~ "geo=anywhere"
      assert query =~ "tag=React%2CJavaScript"
      assert job.title == "Frontend Engineer"
      assert job.salary == "USD 60,000–80,000 / yearly"
      assert id("CSS") in job.skill_ids
    end

    test "Himalayas drops jobs limited to some countries and reads Unix dates" do
      {:ok, [job]} = Sources.fetch({:himalayas, "React"}, [])

      assert_received {:jobs, "himalayas.app", query}
      assert query =~ "worldwide=true"
      assert job.title == "JavaScript Engineer"
      assert job.url == "https://himalayas.app/companies/tailspin/jobs/javascript-engineer"
      assert %DateTime{} = job.published_at
      assert id("JavaScript") in job.skill_ids
    end

    test "fetch_all asks every source, and the cache answers the second time" do
      assert {jobs, answered, []} = Sources.fetch_all(["React", "JavaScript"])
      assert Enum.sort(answered) == [:himalayas, :jobicy, :remotive]
      assert length(jobs) == 4

      # Two Himalayas searches return the same job: it's listed once.
      assert jobs |> Enum.map(& &1.id) |> Enum.uniq() |> length() == 4

      flush_requests()
      assert {^jobs, _answered, []} = Sources.fetch_all(["React", "JavaScript"])
      refute_received {:jobs, _host, _query}
    end

    test "a failing source is left out and named" do
      JobsStub.stub(%{"jobicy.com" => 503})

      assert {jobs, answered, [:jobicy]} = Sources.fetch_all(["React"])
      assert Enum.sort(answered) == [:himalayas, :remotive]
      refute Enum.any?(jobs, &(&1.source == :jobicy))
    end
  end

  describe "cache" do
    test "keeps the last good answer when a refresh fails" do
      assert {:ok, :first} = Cache.fetch(:key, fn -> {:ok, :first} end)
      assert {:ok, :first} = Cache.fetch(:key, fn -> flunk("cached answer expected") end)

      expire(:key)
      assert {:ok, :first} = Cache.fetch(:key, fn -> {:error, :unreachable} end)
      # The stale answer is now kept for a while instead of retrying at once.
      assert {:ok, :first} = Cache.fetch(:key, fn -> flunk("retry too soon") end)
    end

    test "answers uncached when the cache process isn't running" do
      :ok = Supervisor.terminate_child(SkillPaths.Supervisor, Cache)
      on_exit(fn -> Supervisor.restart_child(SkillPaths.Supervisor, Cache) end)

      assert {:ok, :fresh} = Cache.fetch(:key, fn -> {:ok, :fresh} end)
      assert {:ok, :again} = Cache.fetch(:key, fn -> {:ok, :again} end)
    end

    test "remembers a failure briefly when there's nothing to fall back on" do
      assert {:error, :unreachable} = Cache.fetch(:other, fn -> {:error, :unreachable} end)
      assert {:error, :unreachable} = Cache.fetch(:other, fn -> flunk("retry too soon") end)
    end
  end

  test "plain_text strips tags, scripts and entities" do
    html = "<p>Hello&nbsp;<b>world</b> &amp; you</p><script>alert(1)</script><ul><li>&#x41;PI</li></ul>"
    assert Sources.plain_text(html) == "Hello world & you\nAPI"
  end

  describe "match" do
    defp job(id, title, skills, opts \\ []) do
      %Job{
        id: id,
        source: :remotive,
        title: title,
        url: "https://example.com/#{id}",
        company: Keyword.get(opts, :company, "Co #{id}"),
        skill_ids: Enum.map(skills, &id/1),
        title_skill_ids: Enum.map(Keyword.get(opts, :in_title, []), &id/1),
        published_at: Keyword.get(opts, :published_at)
      }
    end

    test "ranks by level, title and just-learned skills, and explains each result" do
      levels = %{id("Python") => 4, id("Docker") => 2, id("FastAPI") => 2}

      jobs = [
        job("a", "Python Developer", ~w(Python Kubernetes), in_title: ~w(Python)),
        job("b", "Backend Engineer", ~w(Python Docker FastAPI)),
        job("c", "Java Developer", ~w(Java), in_title: ~w(Java)),
        job("d", "Platform Engineer", ~w(Docker Kubernetes))
      ]

      [first, second] = Match.rank(jobs, levels, [id("FastAPI")])

      assert first.job.id == "b"
      assert first.matched == Enum.map(~w(Python Docker FastAPI), &id/1)
      assert first.learned == [id("FastAPI")]
      assert second.job.id == "a"
      assert second.missing == [id("Kubernetes")]
      # "d" shares one skill, not in its title; "c" shares nothing.
    end

    test "keeps at most three jobs per company" do
      levels = %{id("Python") => 3}
      jobs = for n <- 1..5, do: job("p#{n}", "Python Dev", ~w(Python), in_title: ~w(Python), company: "Bigco")

      assert length(Match.rank(jobs, levels, [])) == 3
    end
  end

  describe "context" do
    test "unlocks only when every step is done" do
      done = %PathStep{status: :done}

      refute Jobs.unlocked?(nil)
      assert Jobs.unlocked?(%LearningPath{steps: [done, done]})
      refute Jobs.unlocked?(%LearningPath{steps: [done, %PathStep{status: :pending}]})
      refute Jobs.unlocked?(%LearningPath{steps: [done, %PathStep{status: :skipped}]})

      skipped = %PathStep{status: :skipped, title: "Learn Docker"}

      assert %{done: 1, total: 3, pending: 1, skipped: [^skipped]} =
               Jobs.blockers(%LearningPath{steps: [done, %PathStep{status: :pending}, skipped]})
    end

    test "searches for what the path taught first, then the strongest skills" do
      levels = %{id("Python") => 5, id("React.js") => 2, id("SQL") => 4}
      assert Jobs.search_terms(levels, [id("React.js")]) == ["React", "Python", "SQL"]
    end

    test "find matches the stubbed jobs to the learner, without AI" do
      JobsStub.stub()
      profile = with_skills(profile_fixture(), [{"JavaScript", 3}, {"React.js", 3}])
      path = %LearningPath{steps: [%PathStep{skill_id: id("React.js"), status: :done}]}

      %{results: results, answered: answered, failed: []} = Jobs.find(profile, path)

      assert length(answered) == 3
      titles = Enum.map(results, & &1.job.title)
      assert "Senior React Developer" in titles
      assert "JavaScript Engineer" in titles
      refute "Accountant" in titles
      assert Enum.all?(results, &(&1.learned == [id("React.js")] or &1.learned == []))
    end
  end

  defp expire(key) do
    [{^key, result, _until}] = :ets.lookup(Cache, key)
    :ets.insert(Cache, {key, result, System.monotonic_time(:millisecond) - 1})
  end

  defp flush_requests do
    receive do
      {:jobs, _host, _query} -> flush_requests()
    after
      0 -> :ok
    end
  end
end
