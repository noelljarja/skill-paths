defmodule SkillPaths.GitHub.Client do
  @moduledoc """
  Reads a user's public GitHub data. No key is needed; an optional
  `GITHUB_TOKEN` raises GitHub's limit from 60 to 5,000 API requests an
  hour. The token is only sent to api.github.com, never logged or stored.

  About ten API requests per import:

    1. the user (`/users/:user`): name and bio;
    2. their own repos (`/users/:user/repos`): language, topics, description;
    3. byte counts per language for the most recently pushed repos.

  Dependency manifests (package.json, requirements.txt…) and, for AI reading,
  READMEs come from raw.githubusercontent.com, which doesn't count against
  the API limit. Only the manifests that fit a repo's languages are asked
  for. Files run concurrently under a time limit; a slow or missing file is
  simply left out.
  """

  alias SkillPaths.GitHub

  @api "https://api.github.com"
  @raw "https://raw.githubusercontent.com"
  @detailed_repos 8
  @max_file_bytes 200_000
  @readme_chars 1_500
  @file_timeout 8_000

  # Which manifests to look for, by the languages a repo uses.
  @manifests [
    {~w(JavaScript TypeScript Vue), ["package.json"]},
    {["Python", "Jupyter Notebook"], ["requirements.txt", "pyproject.toml"]},
    {~w(PHP Blade), ["composer.json"]},
    {~w(Java Kotlin), ["pom.xml", "build.gradle", "build.gradle.kts"]},
    {~w(Go), ["go.mod"]},
    {~w(Dart), ["pubspec.yaml"]}
  ]

  @type error :: :not_found | {:rate_limited, DateTime.t() | nil} | :unreachable

  @doc """
  The user's profile and own repos (forks left out), newest push first. The
  first #{@detailed_repos} repos also get byte counts per language and
  manifests; with `readmes: true` their README excerpts too. `:req_options`
  are merged into every request (tests plug in `Req.Test`).
  """
  @spec fetch(String.t(), keyword()) :: {:ok, GitHub.data()} | {:error, error()}
  def fetch(username, opts \\ []) do
    with {:ok, user} <- api("/users/#{username}", [], opts),
         {:ok, repos} <- api("/users/#{username}/repos", [per_page: 100, sort: "pushed", type: "owner"], opts) do
      repos =
        repos
        |> Enum.reject(& &1["fork"])
        |> Enum.map(&repo/1)
        |> Enum.sort_by(&(&1.pushed_at || ""), :desc)

      {detailed, rest} = Enum.split(repos, @detailed_repos)

      {:ok,
       %{
         login: user["login"] || username,
         name: blank_to_nil(user["name"]),
         bio: blank_to_nil(user["bio"]),
         repos: details(username, detailed, opts) ++ rest
       }}
    end
  end

  defp repo(json) do
    %{
      name: json["name"],
      description: blank_to_nil(json["description"]),
      topics: json["topics"] || [],
      language: json["language"],
      languages: %{},
      stars: json["stargazers_count"] || 0,
      pushed_at: json["pushed_at"],
      branch: json["default_branch"] || "HEAD",
      manifests: %{},
      readme: nil
    }
  end

  # Languages first (the manifests to fetch depend on them), then files.
  defp details(username, repos, opts) do
    with_languages =
      concurrently(repos, fn repo ->
        case api("/repos/#{username}/#{repo.name}/languages", [], opts) do
          {:ok, %{} = languages} -> %{repo | languages: languages}
          _error -> repo
        end
      end)

    for_result = for(repo <- with_languages, file <- files_for(repo, opts), do: {repo, file})

    fetched =
      for_result
      |> concurrently(fn {repo, file} -> {repo.name, file, raw(username, repo, file, opts)} end)
      |> Enum.reject(fn {_name, _file, content} -> is_nil(content) end)

    Enum.map(with_languages, fn repo ->
      own = for {name, file, content} <- fetched, name == repo.name, do: {file, content}
      {readme, manifests} = Enum.split_with(own, fn {file, _content} -> file == "README.md" end)

      %{
        repo
        | manifests: Map.new(manifests),
          readme: Enum.find_value(readme, fn {_file, text} -> String.slice(text, 0, @readme_chars) end)
      }
    end)
  end

  defp files_for(repo, opts) do
    used = MapSet.new([repo.language | Map.keys(repo.languages)])

    manifests =
      for {languages, files} <- @manifests, Enum.any?(languages, &(&1 in used)), file <- files, do: file

    if Keyword.get(opts, :readmes, false), do: manifests ++ ["README.md"], else: manifests
  end

  # Results in input order; a task that fails or times out yields its input
  # unchanged for languages, or nil content for files.
  defp concurrently(items, fun) do
    items
    |> Task.async_stream(fun, max_concurrency: 8, timeout: @file_timeout, on_timeout: :kill_task)
    |> Enum.zip(items)
    |> Enum.map(fn
      {{:ok, result}, _item} -> result
      {{:exit, _reason}, {repo, file}} -> {repo.name, file, nil}
      {{:exit, _reason}, repo} -> repo
    end)
  end

  defp api(path, params, opts) do
    opts
    |> req()
    |> Req.get(url: @api <> path, params: params, headers: api_headers())
    |> api_result()
  end

  defp api_result({:ok, %Req.Response{status: 200, body: body}}) when is_map(body) or is_list(body), do: {:ok, body}
  defp api_result({:ok, %Req.Response{status: 404}}), do: {:error, :not_found}

  defp api_result({:ok, %Req.Response{status: status} = response}) when status in [403, 429] do
    if rate_limited?(response), do: {:error, {:rate_limited, reset_at(response)}}, else: {:error, :unreachable}
  end

  defp api_result(_other), do: {:error, :unreachable}

  defp rate_limited?(response) do
    Req.Response.get_header(response, "x-ratelimit-remaining") == ["0"] or
      Req.Response.get_header(response, "retry-after") != []
  end

  defp reset_at(response) do
    with [reset | _] <- Req.Response.get_header(response, "x-ratelimit-reset"),
         {seconds, ""} <- Integer.parse(reset),
         {:ok, time} <- DateTime.from_unix(seconds) do
      time
    else
      _ -> nil
    end
  end

  # Raw files: the host is fixed and the path parts come from GitHub's own
  # answer (validated username, repo name, branch), each URL-encoded.
  defp raw(username, repo, file, opts) do
    url = Enum.join([@raw, username, URI.encode(repo.name), URI.encode(repo.branch), file], "/")

    case Req.get(req(opts), url: url, decode_body: false, headers: [{"user-agent", user_agent()}]) do
      {:ok, %Req.Response{status: 200, body: body}} when byte_size(body) <= @max_file_bytes ->
        String.replace_invalid(body, "")

      _missing_or_too_large ->
        nil
    end
  end

  defp api_headers do
    base = [
      {"accept", "application/vnd.github+json"},
      {"x-github-api-version", "2022-11-28"},
      {"user-agent", user_agent()}
    ]

    case GitHub.token() do
      nil -> base
      token -> [{"authorization", "Bearer " <> token} | base]
    end
  end

  defp user_agent, do: "SkillPaths (skill profile import)"

  defp req(opts) do
    [retry: false, receive_timeout: 6_000, connect_options: [timeout: 4_000]]
    |> Req.new()
    |> Req.merge(Keyword.get(GitHub.config(), :req_options, []))
    |> Req.merge(Keyword.get(opts, :req_options, []))
  end

  defp blank_to_nil(value) when is_binary(value) do
    if String.trim(value) == "", do: nil, else: String.trim(value)
  end

  defp blank_to_nil(_value), do: nil
end
