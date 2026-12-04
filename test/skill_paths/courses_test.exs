defmodule SkillPaths.CoursesTest do
  use SkillPaths.DataCase, async: false

  import SkillPaths.Fixtures

  alias SkillPaths.Agent.CourseFinder
  alias SkillPaths.Agent.Result
  alias SkillPaths.Courses
  alias SkillPaths.Courses.Catalog
  alias SkillPaths.Courses.LinkCheck
  alias SkillPaths.Courses.Links
  alias SkillPaths.Courses.YouTube
  alias SkillPaths.LLM.Health
  alias SkillPaths.LLM.TestAdapter
  alias SkillPaths.Paths.PathStep
  alias SkillPaths.Skills

  @moduletag :capture_log

  # Stand-in for YouTube and course sites: `routes` maps {host, path} to a
  # response function; anything else fails the test, so nothing unexpected
  # (or off the allowlist) is ever requested.
  defp stub_web(routes) do
    test_pid = self()

    Req.Test.stub(Courses, fn conn ->
      send(test_pid, {:requested, conn.method, conn.host, conn.request_path})

      case Map.fetch(routes, {conn.host, conn.request_path}) do
        {:ok, respond} -> respond.(conn)
        :error -> flunk("unexpected request to #{conn.host}#{conn.request_path}")
      end
    end)
  end

  defp oembed(conn) do
    case Plug.Conn.fetch_query_params(conn).query_params["url"] do
      "https://www.youtube.com/watch?v=REALvideo01" ->
        Req.Test.json(conn, %{
          "title" => "The real title",
          "author_name" => "Real Channel",
          "thumbnail_url" => "https://i.ytimg.com/vi/REALvideo01/hqdefault.jpg"
        })

      "https://www.youtube.com/watch?v=NOEMBED0001" ->
        Plug.Conn.send_resp(conn, 401, "Unauthorized")

      _invented ->
        # What YouTube really sends: plain text, labelled as JSON.
        conn |> Plug.Conn.put_resp_content_type("application/json") |> Plug.Conn.send_resp(404, "Not Found")
    end
  end

  defp ok(conn), do: Plug.Conn.send_resp(conn, 200, "")

  describe "Links" do
    test "recognises YouTube videos and playlists in their usual URL shapes" do
      assert Links.youtube("https://www.youtube.com/watch?v=rfscVS0vtbw&t=60") == {:video, "rfscVS0vtbw"}
      assert Links.youtube("https://youtu.be/rfscVS0vtbw") == {:video, "rfscVS0vtbw"}
      assert Links.youtube("https://m.youtube.com/shorts/rfscVS0vtbw") == {:video, "rfscVS0vtbw"}
      assert Links.youtube("https://www.youtube-nocookie.com/embed/rfscVS0vtbw") == {:video, "rfscVS0vtbw"}
      assert Links.youtube("https://www.youtube.com/playlist?list=PLWKjhJtqVAbn") == {:playlist, "PLWKjhJtqVAbn"}
      assert Links.youtube("https://www.youtube.com/watch?v=short") == nil
      assert Links.youtube("https://vimeo.com/123") == nil
    end

    test "allows only https links to free-learning sites, subdomains included" do
      assert Links.allowed?("https://www.freecodecamp.org/learn")
      assert Links.allowed?("https://learn.microsoft.com/en-us/training/")
      refute Links.allowed?("http://www.freecodecamp.org/learn")
      refute Links.allowed?("https://freecodecamp.org.evil.example/learn")
      refute Links.allowed?("https://localhost/admin")
      refute Links.allowed?("not a url")
    end

    test "search links are built, so they always work" do
      [youtube | _] = Links.search_items("Docker", ["docker for beginners"])
      assert youtube.url == "https://www.youtube.com/results?search_query=docker+for+beginners"
    end
  end

  describe "YouTube.oembed/3" do
    setup do
      stub_web(%{{"www.youtube.com", "/oembed"} => &oembed/1})
      :ok
    end

    test "returns YouTube's own title, channel and thumbnail for a real video" do
      assert {:ok, %{title: "The real title", author: "Real Channel"}} = YouTube.oembed(:video, "REALvideo01")
    end

    test "tells invented ids from videos that can't be embedded" do
      assert {:error, :not_found} = YouTube.oembed(:video, "INVENTED001")
      assert {:error, :not_embeddable} = YouTube.oembed(:video, "NOEMBED0001")
    end

    test "a network failure is :unreachable, not a crash" do
      Req.Test.stub(Courses, &Req.Test.transport_error(&1, :timeout))
      assert {:error, :unreachable} = YouTube.oembed(:video, "REALvideo01")
    end
  end

  describe "YouTube.search/2" do
    setup do
      previous = Application.get_env(:skill_paths, Courses)
      Application.put_env(:skill_paths, Courses, Keyword.put(previous, :youtube_api_key, "yt-secret"))
      on_exit(fn -> Application.put_env(:skill_paths, Courses, previous) end)
    end

    test "sends the key in a header, never the URL, and returns embeddable videos" do
      stub_web(%{
        {"www.googleapis.com", "/youtube/v3/search"} => fn conn ->
          assert Plug.Conn.get_req_header(conn, "x-goog-api-key") == ["yt-secret"]
          refute conn.query_string =~ "yt-secret"
          assert conn.query_string =~ "videoEmbeddable=true"

          Req.Test.json(conn, %{
            "items" => [
              %{
                "id" => %{"videoId" => "abcdefghijk"},
                "snippet" => %{"title" => "Docker &amp; K8s: a beginner&#39;s guide", "channelTitle" => "Chan"}
              }
            ]
          })
        end
      })

      assert {:ok, [video]} = YouTube.search("docker")
      assert %{kind: :video, youtube_id: "abcdefghijk", title: "Docker & K8s: a beginner's guide"} = video
      assert video.thumbnail_url == Links.thumbnail_url("abcdefghijk")
    end

    test "a rejected key or exhausted quota is an error the finder can fall back from" do
      stub_web(%{{"www.googleapis.com", "/youtube/v3/search"} => &Plug.Conn.send_resp(&1, 403, "quotaExceeded")})
      assert {:error, :rejected} = YouTube.search("docker")
    end
  end

  describe "LinkCheck" do
    test "never fetches a site off the allowlist" do
      stub_web(%{})
      refute LinkCheck.reachable?("https://some-blog.example/terraform")
      refute_received {:requested, _, _, _}
    end

    test "falls back to GET when HEAD is refused, and rejects missing pages" do
      stub_web(%{
        {"kubernetes.io", "/docs/"} => fn conn ->
          if conn.method == "HEAD", do: Plug.Conn.send_resp(conn, 405, ""), else: ok(conn)
        end,
        {"kubernetes.io", "/gone/"} => &Plug.Conn.send_resp(&1, 404, "")
      })

      assert LinkCheck.reachable?("https://kubernetes.io/docs/")
      refute LinkCheck.reachable?("https://kubernetes.io/gone/")
    end

    test "follows redirects only while they stay on the allowlist" do
      redirect = fn to -> &(&1 |> Plug.Conn.put_resp_header("location", to) |> Plug.Conn.send_resp(302, "")) end

      stub_web(%{
        {"docs.docker.com", "/old"} => redirect.("/new"),
        {"docs.docker.com", "/new"} => &ok/1,
        {"docs.docker.com", "/away"} => redirect.("https://some-blog.example/")
      })

      assert LinkCheck.reachable?("https://docs.docker.com/old")
      refute LinkCheck.reachable?("https://docs.docker.com/away")
    end
  end

  describe "CourseFinder" do
    setup do
      health = start_supervised!({Health, name: nil, broadcast: false})
      %{opts: [health: health, timeout_ms: 300]}
    end

    defp model_answer(answer), do: [TestAdapter.provider(:mock, fn _ -> {:ok, Jason.encode!(answer)} end)]

    test "keeps only suggestions that survive the checks, with YouTube's own titles", %{opts: opts} do
      stub_web(%{
        {"www.youtube.com", "/oembed"} => &oembed/1,
        {"docs.docker.com", "/get-started/"} => &ok/1
      })

      answer = %{
        "queries" => ["docker crash course"],
        "resources" => [
          %{"url" => "https://www.youtube.com/watch?v=REALvideo01", "title" => "A title the model made up"},
          %{"url" => "https://youtu.be/INVENTED001", "title" => "Plausible but fake"},
          %{"url" => "https://www.youtube.com/watch?v=NOEMBED0001", "title" => "Can't be embedded"},
          %{"url" => "https://docs.docker.com/get-started/", "title" => "Get started", "provider" => "Docker"},
          %{"url" => "https://some-blog.example/docker", "title" => "Off the allowlist"},
          %{"url" => "http://insecure.example", "title" => "Not https"}
        ]
      }

      result = CourseFinder.find(id("Docker"), 0, 2, [providers: model_answer(answer)] ++ opts)

      assert %Result{source: :llm} = result
      titles = Enum.map(result.value.items, & &1.title)

      assert [%{kind: :video, title: "The real title", provider: "Real Channel"} | _] = result.value.items
      assert "Get started" in titles
      refute "Plausible but fake" in titles
      refute "Can't be embedded" in titles
      refute "Off the allowlist" in titles
      # Catalog videos fill in, and search links (built from the model's query) come last.
      assert Enum.any?(result.value.items, &(&1.youtube_id == "3c-iBn73dDE"))
      assert %{kind: :search, title: "Search YouTube: “docker crash course”"} = Enum.at(result.value.items, -3)
    end

    test "without an AI it still gives catalog videos and search links, with no network calls", %{opts: opts} do
      stub_web(%{})
      result = CourseFinder.find(id("Python"), 0, 2, [providers: []] ++ opts)

      assert %Result{source: :offline, attempts: []} = result
      assert [%{kind: :video, youtube_id: "rfscVS0vtbw"}, %{kind: :video} | searches] = result.value.items
      assert Enum.all?(searches, &(&1.kind == :search))
      refute_received {:requested, _, _, _}
    end

    test "an answer with nothing usable counts as a failed attempt" do
      assert {:error, _} = CourseFinder.validate(%{"resources" => [%{"url" => "ftp://x"}], "queries" => [""]})
      assert {:ok, %{queries: ["ok"]}} = CourseFinder.validate(%{"queries" => ["ok"]})
    end
  end

  describe "Courses.find/2" do
    test "stores the list per skill and level, and searching again replaces it" do
      stub_web(%{})
      step = %PathStep{skill_id: id("Git"), from_level: 0, to_level: 2}

      assert {:ok, first} = Courses.find(step, providers: [])
      assert first.by_ai == false
      assert first.source =~ "Offline"
      assert {:ok, again} = Courses.find(step, providers: [])
      assert again.id == first.id

      git = id("Git")
      assert %{{^git, 2} => %{items: [%{youtube_id: "RGOj5yH7evk"} | _]}} = Courses.lists_for([step])
    end
  end

  test "every catalog entry is a graph skill with a well-formed video id" do
    for name <- Catalog.skill_names() do
      assert Skills.find_by_name(name), "#{name} is not a graph skill"
      assert Enum.all?(Catalog.videos(name), &(&1.youtube_id =~ ~r/^[\w-]{11}$/))
    end
  end
end
