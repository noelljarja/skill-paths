defmodule SkillPathsWeb.ProfileFlowTest do
  @moduledoc """
  Walks the five capabilities through the UI. No LLM provider is configured
  in tests, so the agent features exercise their offline fallback here (the
  LLM paths are covered in SkillPaths.AgentTest).
  """
  use SkillPathsWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import SkillPaths.Fixtures

  alias SkillPaths.GitHubStub
  alias SkillPaths.Goals
  alias SkillPaths.Jobs
  alias SkillPaths.JobsStub
  alias SkillPaths.Paths
  alias SkillPaths.Planner
  alias SkillPaths.Profiles

  test "creating a profile leads to the skill profile page", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    assert has_element?(view, "#profiles-empty")

    {:ok, _view, html} =
      view
      |> form("#profile-form",
        profile: %{name: "Grace", years_experience: 5, goal_type: "role", goal_text: "DevOps engineer"}
      )
      |> render_submit()
      |> follow_redirect(conn)

    assert html =~ "Grace"
    assert html =~ "No skills yet"
  end

  test "the AI menu's key check explains when no provider is configured", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")
    assert has_element?(view, "#ai-menu", "offline mode")

    view |> element("#ai-check") |> render_click()
    assert render(view) =~ "No provider is configured yet"
  end

  describe "profile from a CV" do
    @docx_type "application/vnd.openxmlformats-officedocument.wordprocessingml.document"

    defp upload_cv(view, name, content, type) do
      view |> file_input("#cv-form", :cv, [%{name: name, content: content, type: type}]) |> render_upload(name)
      view |> form("#cv-form", %{mode: "offline"}) |> render_submit()
    end

    test "offline scan, review, then create with only the ticked skills", %{conn: conn} do
      {:ok, index, _html} = live(conn, ~p"/")
      assert has_element?(index, "#from-cv")

      {:ok, view, _html} = live(conn, ~p"/profiles/from-cv")
      # No AI key in tests: AI reading is offered but disabled.
      assert has_element?(view, "input[name=mode][value=ai][disabled]")

      upload_cv(view, "cv.docx", File.read!(cv_fixture("docx")), @docx_type)

      assert has_element?(view, "#cv-source", "Offline scan")
      assert has_element?(view, "#cv-skill-#{id("Python")}", "Python (expert)")
      assert view |> element("#cv-profile-form input[name='profile[name]']") |> render() =~ "Alex Example"

      {:ok, _view, html} =
        view
        |> form("#cv-profile-form", %{
          profile: %{name: "Alex"},
          skills: %{"#{id("Docker")}" => %{include: "false"}, "#{id("Redis")}" => %{level: "4"}}
        })
        |> render_submit()
        |> follow_redirect(conn)

      assert html =~ "skills from your CV"
      [profile] = Profiles.list_profiles()
      levels = Profiles.skill_levels(profile)
      assert %{name: "Alex", years_experience: 7} = profile
      assert levels[id("Python")] == 5
      assert levels[id("Redis")] == 4
      refute Map.has_key?(levels, id("Docker"))
    end

    test "explains a file it can't read and stays on the upload step", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/profiles/from-cv")

      html = upload_cv(view, "cv.pdf", "not really a pdf", "application/pdf")

      assert html =~ "a PDF or Word file"
      assert has_element?(view, "#cv-form")
    end
  end

  describe "profile from GitHub" do
    setup do
      GitHubStub.stub()
      :ok
    end

    test "link checked as you type, read without AI, reviewed, then created with the link", %{conn: conn} do
      {:ok, index, _html} = live(conn, ~p"/")
      assert has_element?(index, "#from-github")

      {:ok, view, _html} = live(conn, ~p"/profiles/from-github")
      assert has_element?(view, "input[name=mode][value=ai][disabled]")

      html = view |> form("#github-form", %{github: %{url: "https://github.com/octo-dev/shop-api"}}) |> render_change()
      assert html =~ "That&#39;s a repository link"

      view |> form("#github-form", %{github: %{url: "github.com/octo-dev"}, mode: "offline"}) |> render_submit()
      render_async(view)

      assert has_element?(view, "#github-source", "Read without AI")
      assert has_element?(view, "#github-skill-#{id("TypeScript")}", "Used in 1 of 2 public repos")
      assert has_element?(view, "#github-skill-#{id("Jest")}", "Dependency in package.json of web-shop")

      assert view |> element("#github-profile-form input[name='profile[github_url]']") |> render() =~
               "https://github.com/octo-dev"

      {:ok, _view, html} =
        view
        |> form("#github-profile-form", %{
          profile: %{name: "Octo"},
          skills: %{"#{id("CSS")}" => %{include: "false"}}
        })
        |> render_submit()
        |> follow_redirect(conn)

      assert html =~ "skills from GitHub"
      assert html =~ "github.com/octo-dev"
      [profile] = Profiles.list_profiles()
      levels = Profiles.skill_levels(profile)
      assert %{name: "Octo", years_experience: 6, github_url: "https://github.com/octo-dev"} = profile
      assert levels[id("Python")] == 4
      refute Map.has_key?(levels, id("CSS"))
    end

    test "an invalid link isn't sent to GitHub, and GitHub's errors are explained", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/profiles/from-github")

      html = view |> form("#github-form", %{github: %{url: "https://gitlab.com/octo-dev"}}) |> render_submit()
      assert html =~ "link to gitlab.com, not GitHub"
      refute_received {:github, _, _, _}

      view |> form("#github-form", %{github: %{url: "https://github.com/nobody-here"}}) |> render_submit()
      assert render_async(view) =~ "No GitHub account has that username"
      assert has_element?(view, "#github-form")
    end
  end

  describe "skill profile" do
    test "adds, levels and removes skills", %{conn: conn} do
      profile = profile_fixture()
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}")

      view |> form("#add-skill-form", skill: %{name: "python", level: "3", years: "2"}) |> render_submit()
      assert has_element?(view, "#skill-#{id("Python")}")

      view |> form("#skill-level-#{id("Python")}", %{level: "4"}) |> render_change()
      assert Profiles.skill_levels(profile)[id("Python")] == 4

      view |> element("#skill-#{id("Python")} button") |> render_click()
      refute has_element?(view, "#skill-#{id("Python")}")
    end

    test "the GitHub link is validated and shown with the profile", %{conn: conn} do
      profile = profile_fixture()
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}")

      html = view |> form("#experience-form", profile: %{github_url: "https://github.com/settings"}) |> render_change()
      assert html =~ "a GitHub page, not a profile"

      view |> form("#experience-form", profile: %{github_url: "github.com/ada-l"}) |> render_submit()
      assert has_element?(view, "#profile-github[href='https://github.com/ada-l']", "github.com/ada-l")
    end

    test "rejects a skill that isn't in the graph", %{conn: conn} do
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile_fixture()}")
      html = view |> form("#add-skill-form", skill: %{name: "Cobol", level: "2", years: "0"}) |> render_submit()
      assert html =~ "isn&#39;t in the skill graph"
    end
  end

  describe "goal & gap" do
    test "a template becomes targets and the gap includes foundations", %{conn: conn} do
      profile = with_skills(profile_fixture(), [{"HTML", 4}])
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/goal")

      view |> form("#template-form", %{template: "frontend_react"}) |> render_change()
      assert has_element?(view, "#suggestion")
      view |> element("#apply-suggestion") |> render_click()

      assert has_element?(view, "#target-#{id("React.js")}")
      assert has_element?(view, "#gap-#{id("JavaScript")}")
      # HTML at level 4 already meets the template's level 3
      refute has_element?(view, "#gap-#{id("HTML")}")
    end

    test "AI suggestion falls back offline and says why", %{conn: conn} do
      profile = profile_fixture(goal_text: "I want to become a DevOps engineer")
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/goal")

      view |> element("#suggest-button") |> render_click()
      html = render_async(view)

      assert html =~ "no AI provider is configured"
      assert has_element?(view, "#suggestion li")
    end

    test "excluding a target removes it from the gap", %{conn: conn} do
      profile = profile_fixture()
      {:ok, _} = Goals.put_manual_target(profile, id("Docker"), 3)
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/goal")

      assert has_element?(view, "#gap-#{id("Docker")}")
      view |> element("#target-#{id("Docker")} button") |> render_click()
      refute has_element?(view, "#gap-#{id("Docker")}")
    end
  end

  describe "learning path and progress" do
    setup do
      profile = profile_fixture()
      {:ok, _} = Goals.put_manual_target(profile, id("React.js"), 3)
      %{profile: profile}
    end

    test "building the path shows ordered steps with the next one highlighted", %{conn: conn, profile: profile} do
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/goal")

      {:ok, view, _html} = view |> element("#build-path") |> render_click() |> follow_redirect(conn)
      render_async(view)

      %{steps: [js, react]} = Paths.get_active_path(profile.id)
      assert has_element?(view, "#step-#{js.id}", "Next up")
      assert has_element?(view, "#step-#{react.id}")
      assert has_element?(view, "#enrich-source", "no AI provider is configured")
    end

    test "the next step gets a course slideshow; slides move and videos play in place", %{conn: conn, profile: profile} do
      {:ok, %{steps: [js, react]}} = Planner.build_path(profile)
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/path")
      render_async(view)

      # Found without a click for the next step (offline here: catalog + search links).
      assert has_element?(view, "#courses-#{js.id}", "1 / 5")
      assert has_element?(view, "#slide-#{js.id} button[aria-label^='Play Learn JavaScript']")
      # Later steps wait for a click, so no AI quota is spent up front.
      assert has_element?(view, "#find-courses-#{react.id}")

      view |> element("#courses-#{js.id} button[aria-label='Next']") |> render_click()
      assert has_element?(view, "#courses-#{js.id}", "2 / 5")

      view |> element("#slide-#{js.id} button[aria-label^='Play']") |> render_click()
      assert has_element?(view, "#slide-#{js.id} iframe[src^='https://www.youtube-nocookie.com/embed/W6NZfCO5SIk']")

      view |> element("#find-courses-#{react.id}") |> render_click()
      render_async(view)
      assert has_element?(view, "#courses-#{react.id}", "React Course")
    end

    test "finishing a step with the coach updates progress and names the next step", %{conn: conn, profile: profile} do
      {:ok, %{steps: [js, react]}} = Planner.build_path(profile)
      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/path")

      view |> element("#finish-#{js.id}") |> render_click()
      view |> form("#finish-form", %{note: "Built a todo app"}) |> render_change()
      view |> element("#ask-coach") |> render_click()
      assert render_async(view) =~ "Tell me a bit more"

      html = view |> form("#finish-form", %{note: "Built a todo app"}) |> render_submit()

      assert html =~ "Next up: #{react.title}"
      assert has_element?(view, "#step-#{react.id}", "Next up")
      assert Profiles.skill_levels(profile)[id("JavaScript")] == 2
    end

    test "a changed goal is previewed, then applied as a new version", %{conn: conn, profile: profile} do
      {:ok, _} = Planner.build_path(profile)
      {:ok, _} = Goals.put_manual_target(profile, id("Docker"), 2)

      {:ok, view, _html} = live(conn, ~p"/profiles/#{profile}/path")
      assert has_element?(view, "#replan", "Add Docker")

      view |> element("#apply-replan") |> render_click()
      refute has_element?(view, "#replan")
      assert has_element?(view, "#path-summary", "version 2")
    end
  end

  describe "jobs tab" do
    setup do
      Jobs.Cache.clear()
      JobsStub.stub()
      profile = profile_fixture()
      {:ok, _} = Goals.put_manual_target(profile, id("React.js"), 3)
      {:ok, %{steps: [js, react]}} = Planner.build_path(profile)
      %{profile: profile, js: js, react: react}
    end

    test "stays locked until every step is finished, not skipped", %{conn: conn, profile: profile, react: react} do
      {:ok, jobs, _html} = live(conn, ~p"/profiles/#{profile}/jobs")
      assert has_element?(jobs, "#tab-jobs")
      assert has_element?(jobs, "#jobs-progress", "0 of 2 steps finished")
      refute has_element?(jobs, "#join-proxify")
      refute_received {:jobs, _host, _query}

      {:ok, path, _html} = live(conn, ~p"/profiles/#{profile}/path")
      path |> element("#step-#{react.id} button", "Skip") |> render_click()

      {:ok, jobs, _html} = live(conn, ~p"/profiles/#{profile}/jobs")
      assert has_element?(jobs, "#jobs-skipped", react.title)
      refute has_element?(jobs, "#join-proxify")
    end

    test "finishing every step unlocks Join Proxify and matched remote jobs",
         %{conn: conn, profile: profile, js: js, react: react} do
      {:ok, path, _html} = live(conn, ~p"/profiles/#{profile}/path")

      for step <- [js, react] do
        path |> element("#finish-#{step.id}") |> render_click()
        path |> form("#finish-form", %{note: "Built a small app with it"}) |> render_submit()
      end

      assert has_element?(path, "#path-complete")
      {:ok, jobs, _html} = path |> element("#see-jobs") |> render_click() |> follow_redirect(conn)

      assert has_element?(jobs, "#join-proxify[href='https://talent.proxify.io/apply?referrer_id=5b39efee']")
      render_async(jobs)

      assert has_element?(jobs, "#jobs", "Senior React Developer")
      assert has_element?(jobs, "#jobs", "Apply on Remotive")
      assert has_element?(jobs, "#jobs", "JavaScript Engineer")
      refute has_element?(jobs, "#jobs", "Accountant")
      refute has_element?(jobs, "#jobs", "React Engineer")
      assert has_element?(jobs, "#jobs-note", "From Remotive, Jobicy, Himalayas")
    end

    test "says so when no job board answers, and can try again", %{conn: conn, profile: profile, js: js, react: react} do
      JobsStub.stub(%{"remotive.com" => 503, "jobicy.com" => 503, "himalayas.app" => 503})
      for step <- [js, react], do: {:ok, _} = SkillPaths.Progress.complete_step(step, "Done")

      {:ok, jobs, _html} = live(conn, ~p"/profiles/#{profile}/jobs")
      render_async(jobs)

      assert has_element?(jobs, "#join-proxify")
      assert has_element?(jobs, "#jobs-empty", "couldn't be reached")
    end
  end
end
