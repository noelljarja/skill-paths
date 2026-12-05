defmodule SkillPaths.GitHubStub do
  @moduledoc """
  A stand-in for api.github.com and raw.githubusercontent.com in tests: a
  small fictional account ("octo-dev") with two repos and a fork. Every
  request is reported to the test process as `{:github, host, path, headers}`;
  a request for anything not defined here gets a 404, like GitHub.
  """

  import Plug.Conn

  @api "api.github.com"
  @raw "raw.githubusercontent.com"

  @user %{
    "login" => "octo-dev",
    "name" => "Octo Dev",
    "bio" => "Backend developer with 6 years of experience. Python (expert). octo@example.com"
  }

  @repos [
    %{
      "name" => "shop-api",
      "description" => "REST API for a small shop",
      "topics" => ["fastapi", "docker"],
      "language" => "Python",
      "fork" => false,
      "stargazers_count" => 12,
      "pushed_at" => "2026-11-30T10:00:00Z",
      "default_branch" => "main"
    },
    %{
      "name" => "web-shop",
      "description" => nil,
      "topics" => ["react"],
      "language" => "TypeScript",
      "fork" => false,
      "stargazers_count" => 3,
      "pushed_at" => "2026-10-01T10:00:00Z",
      "default_branch" => "trunk"
    },
    %{"name" => "someone-elses-lib", "language" => "Rust", "fork" => true, "pushed_at" => "2026-12-01T10:00:00Z"}
  ]

  @languages %{
    "shop-api" => %{"Python" => 90_000, "Dockerfile" => 1_000, "Shell" => 200},
    "web-shop" => %{"TypeScript" => 50_000, "CSS" => 5_000, "HTML" => 100}
  }

  @files %{
    "/octo-dev/shop-api/main/requirements.txt" => "fastapi>=0.110\npsycopg2-binary==2.9  # db\n-r dev.txt\n",
    "/octo-dev/shop-api/main/README.md" => "# Shop API\nRuns on Docker Compose with PostgreSQL and Redis.",
    "/octo-dev/web-shop/trunk/package.json" => ~s({"dependencies": {"react": "^19.0.0", "@aws-sdk/client-s3": "^3.0.0"},
          "devDependencies": {"jest": "^30.0.0", "typescript": "^5.6.0"}})
  }

  @doc "Installs the stub. `overrides` maps `{host, path}` to a plug function."
  def stub(overrides \\ %{}) do
    test_pid = self()

    Req.Test.stub(SkillPaths.GitHub, fn conn ->
      send(test_pid, {:github, conn.host, conn.request_path, conn.req_headers})

      case Map.fetch(overrides, {conn.host, conn.request_path}) do
        {:ok, respond} -> respond.(conn)
        :error -> respond(conn, conn.host, conn.request_path)
      end
    end)
  end

  @doc "A 403 like GitHub's when the unauthenticated limit is used up."
  def rate_limited(conn) do
    conn
    |> put_resp_header("x-ratelimit-remaining", "0")
    |> put_resp_header("x-ratelimit-reset", "1764950400")
    |> send_resp(403, ~s({"message": "API rate limit exceeded"}))
  end

  defp respond(conn, @api, "/users/octo-dev"), do: Req.Test.json(conn, @user)
  defp respond(conn, @api, "/users/octo-dev/repos"), do: Req.Test.json(conn, @repos)

  defp respond(conn, @api, "/repos/octo-dev/" <> rest) do
    case String.split(rest, "/") do
      [repo, "languages"] when is_map_key(@languages, repo) -> Req.Test.json(conn, @languages[repo])
      _ -> not_found(conn)
    end
  end

  defp respond(conn, @raw, path) when is_map_key(@files, path), do: send_resp(conn, 200, @files[path])
  defp respond(conn, _host, _path), do: not_found(conn)

  defp not_found(conn), do: send_resp(conn, 404, "Not Found")
end
