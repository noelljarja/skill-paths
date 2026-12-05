defmodule SkillPaths.GitHubTest do
  # Not async: one test sets a GitHub token in the app env.
  use SkillPaths.DataCase, async: false

  alias SkillPaths.GitHub
  alias SkillPaths.GitHub.Signals
  alias SkillPaths.GitHubStub
  alias SkillPaths.Profiles
  alias SkillPaths.Profiles.Links
  alias SkillPaths.Skills
  alias SkillPaths.Skills.Terms

  defp levels(%{skills: skills}), do: Map.new(skills, &{Skills.name(&1.skill_id), &1.level})
  defp evidence(%{skills: skills}, name), do: Enum.find_value(skills, &(Skills.name(&1.skill_id) == name && &1.evidence))

  describe "Links.github/1" do
    test "accepts profile links in their usual forms and normalises them" do
      for input <- [
            "https://github.com/octo-dev",
            "http://github.com/octo-dev/",
            "github.com/octo-dev",
            "www.github.com/octo-dev?tab=repositories",
            "  https://GitHub.com/octo-dev#readme  "
          ] do
        assert {:ok, "https://github.com/octo-dev", "octo-dev"} = Links.github(input), input
      end
    end

    test "rejects other links with the reason" do
      cases = [
        {"", "Enter your GitHub profile link"},
        {"https://gitlab.com/octo-dev", "link to gitlab.com, not GitHub"},
        {"https://github.com.evil.example/octo-dev", "not GitHub"},
        {"https://github.com/octo-dev/shop-api", "repository link"},
        {"https://github.com/", "Add your username"},
        {"https://github.com/settings", "GitHub page, not a profile"},
        {"https://github.com/-octo", "isn't a valid GitHub username"},
        {"https://github.com/octo--dev", "isn't a valid GitHub username"},
        {"https://github.com/#{String.duplicate("a", 40)}", "isn't a valid GitHub username"},
        {"ftp://github.com/octo-dev", "isn't a valid link"},
        {"javascript:alert(1)", "isn't a valid link"}
      ]

      for {input, message} <- cases do
        assert {:error, error} = Links.github(input), input
        assert error =~ message, "#{input}: #{error}"
      end
    end

    test "the profile stores the normalised link, clears it when blank and explains a bad one" do
      {:ok, profile} = Profiles.create_profile(%{name: "Octo", github_url: "github.com/octo-dev/"})
      assert profile.github_url == "https://github.com/octo-dev"

      assert {:error, changeset} = Profiles.update_profile(profile, %{github_url: "https://github.com/octo-dev/repo"})
      assert %{github_url: ["That's a repository link" <> _]} = errors_on(changeset)

      assert {:ok, %{github_url: nil}} = Profiles.update_profile(profile, %{github_url: ""})
      # A cleared years field (GitHub rarely says) saves as 0 instead of failing.
      assert {:ok, %{years_experience: 0}} = Profiles.update_profile(profile, %{years_experience: ""})
    end
  end

  describe "Terms.lookup/1" do
    test "matches topics loosely to graph skills" do
      for {term, name} <- [
            {"react", "React.js"},
            {"reactjs", "React.js"},
            {"github-actions", "GitHub Actions"},
            {"postgres", "PostgreSQL"},
            {"k8s", "Kubernetes"},
            {"go", "Golang"},
            {"C#", "C#"},
            {"c++", "C++"},
            {"tailwindcss", "Tailwind"}
          ] do
        assert Terms.lookup(term) == Skills.find_by_name(name).id, term
      end

      assert Terms.lookup("cobol") == nil
      assert Terms.lookup("") == nil
    end
  end

  describe "Signals" do
    test "every target in the tables is a graph skill" do
      for name <- Signals.targets(), do: assert(Skills.find_by_name(name), "#{name} is not a graph skill")
    end

    test "reads dependencies from each kind of manifest" do
      assert Enum.sort(Signals.manifest("package.json", ~s({"dependencies": {"next": "15", "@nestjs/core": "11"}}))) ==
               Enum.sort(["Next.js", "React.js", "Nest.js", "Node.js"])

      assert Signals.manifest("package.json", "not json") == []
      assert "AWS S3" in Signals.manifest("package.json", ~s({"dependencies": {"@aws-sdk/client-s3": "3"}}))

      assert Signals.manifest("requirements.txt", "Django==5.0\n# flask\n-r base.txt\nscikit_learn>=1") ==
               ["Django", "Machine Learning"]

      pyproject = """
      [project]
      name = "shop"
      dependencies = ["fastapi[standard]>=0.110", "pandas"]
      [tool.poetry.dependencies]
      redis = "^5"
      """

      assert Enum.sort(Signals.manifest("pyproject.toml", pyproject)) ==
               Enum.sort(["FastAPI", "REST API", "Pandas", "Redis"])

      assert Signals.manifest("composer.json", ~s({"require": {"laravel/framework": "^11"}})) == ["Laravel"]

      assert Signals.manifest("build.gradle.kts", ~s{implementation("org.springframework.boot:spring-boot-starter-web")}) ==
               ["Spring Boot"]

      assert Signals.manifest("go.mod", "require github.com/jackc/pgx/v5 v5.7.0") == ["PostgreSQL"]
      assert Signals.manifest("pubspec.yaml", "dependencies:\n  flutter:\n    sdk: flutter") == ["Flutter"]
      assert Signals.manifest("Makefile", "docker build") == []
    end
  end

  describe "fetch and scan without AI" do
    test "reads the repos, languages and manifests, and finds skills with rough levels" do
      GitHubStub.stub()
      assert {:ok, data} = GitHub.fetch("https://github.com/octo-dev")

      # Forks are left out; the newest push comes first.
      assert Enum.map(data.repos, & &1.name) == ["shop-api", "web-shop"]
      assert [%{manifests: %{"requirements.txt" => _}, readme: nil}, %{manifests: %{"package.json" => _}}] = data.repos

      scan = GitHub.scan(data)
      assert %{name: "Octo Dev", years_experience: 6} = scan

      assert levels(scan) == %{
               # The bio says "expert", but code alone never rates above advanced.
               "Python" => 4,
               "TypeScript" => 3,
               "CSS" => 2,
               "Docker" => 2,
               "API" => 2,
               "FastAPI" => 2,
               "REST API" => 2,
               "PostgreSQL" => 2,
               "React.js" => 2,
               "AWS" => 2,
               "AWS S3" => 2,
               "Jest" => 2
             }

      # A 200-byte script in a Python repo doesn't make someone a Bash developer.
      refute Map.has_key?(levels(scan), "Bash")
      assert evidence(scan, "TypeScript") =~ "Used in 1 of 2 public repos (34% of recent code)"
      assert evidence(scan, "Jest") == "Dependency in package.json of web-shop"
      assert evidence(scan, "Docker") == "Topic on shop-api"
    end

    test "asks only for the manifests that fit each repo's languages, and READMEs only when asked" do
      GitHubStub.stub()
      {:ok, _data} = GitHub.fetch("https://github.com/octo-dev")

      raw = collect_raw_paths()
      assert "/octo-dev/shop-api/main/pyproject.toml" in raw
      assert "/octo-dev/web-shop/trunk/package.json" in raw
      refute "/octo-dev/shop-api/main/package.json" in raw
      refute Enum.any?(raw, &String.ends_with?(&1, "README.md"))

      {:ok, data} = GitHub.fetch("https://github.com/octo-dev", readmes: true)
      assert hd(data.repos).readme =~ "Docker Compose with PostgreSQL"
    end

    test "explains a missing account, the rate limit and a bad link" do
      GitHubStub.stub()
      assert {:error, :not_found} = GitHub.fetch("https://github.com/nobody-here")

      GitHubStub.stub(%{{"api.github.com", "/users/octo-dev"} => &GitHubStub.rate_limited/1})
      assert {:error, {:rate_limited, reset_at}} = GitHub.fetch("https://github.com/octo-dev")
      assert GitHub.describe_error({:rate_limited, reset_at}) =~ ~r/until \d\d:\d\d UTC.*GITHUB_TOKEN/

      assert {:error, {:invalid_url, message}} = GitHub.fetch("https://github.com/octo-dev/shop-api")
      assert GitHub.describe_error({:invalid_url, message}) =~ "repository link"
      refute_received {:github, _, "/users/octo-dev/shop-api" <> _, _}
    end

    test "a missing or failing language list or manifest is left out, not fatal" do
      GitHubStub.stub(%{
        {"api.github.com", "/repos/octo-dev/web-shop/languages"} => &Plug.Conn.send_resp(&1, 500, "oops"),
        {"raw.githubusercontent.com", "/octo-dev/shop-api/main/requirements.txt"} =>
          &Plug.Conn.send_resp(&1, 200, String.duplicate("x", 200_001))
      })

      assert {:ok, %{repos: [shop, web]}} = GitHub.fetch("https://github.com/octo-dev")
      assert shop.manifests == %{}
      assert web.languages == %{}
      # The main language still counts.
      assert "TypeScript" in Map.keys(levels(GitHub.scan(%{login: "o", name: nil, bio: nil, repos: [shop, web]})))
    end

    test "a GITHUB_TOKEN goes to the API only, never to raw file downloads" do
      config = Application.get_env(:skill_paths, GitHub, [])
      Application.put_env(:skill_paths, GitHub, Keyword.put(config, :token, "test-token"))
      on_exit(fn -> Application.put_env(:skill_paths, GitHub, config) end)

      GitHubStub.stub()
      {:ok, _data} = GitHub.fetch("https://github.com/octo-dev")

      assert_received {:github, "api.github.com", "/users/octo-dev", api_headers}
      assert {"authorization", "Bearer test-token"} in api_headers

      assert_received {:github, "raw.githubusercontent.com", _path, raw_headers}
      refute List.keymember?(raw_headers, "authorization", 0)
    end
  end

  defp collect_raw_paths(acc \\ []) do
    receive do
      {:github, "raw.githubusercontent.com", path, _headers} -> collect_raw_paths([path | acc])
      {:github, _host, _path, _headers} -> collect_raw_paths(acc)
    after
      0 -> acc
    end
  end
end
