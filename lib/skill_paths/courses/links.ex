defmodule SkillPaths.Courses.Links do
  @moduledoc """
  Pure helpers for course links: recognising YouTube videos and playlists,
  the allowlist of free-learning sites a suggested course may come from, and
  search links (which are built here, so they always work).

  The allowlist matters twice: it keeps recommendations to free, reputable
  sites, and it means the server only ever fetches well-known public hosts
  when it checks a link, never an arbitrary URL a model came up with.
  """

  alias SkillPaths.Courses.Item

  @free_learning_sites ~w(
    freecodecamp.org ocw.mit.edu mitxonline.mit.edu khanacademy.org theodinproject.com
    cs50.harvard.edu pll.harvard.edu edx.org coursera.org classcentral.com
    developer.mozilla.org web.dev javascript.info w3schools.com roadmap.sh exercism.org
    learn.microsoft.com docs.microsoft.com developers.google.com cloudskillsboost.google
    skillbuilder.aws aws.amazon.com docs.aws.amazon.com cloud.google.com
    python.org docs.python.org realpython.com kaggle.com huggingface.co deeplearning.ai
    fast.ai course.fast.ai learnprompting.org platform.openai.com docs.anthropic.com
    python.langchain.com docs.langchain.com
    react.dev vuejs.org angular.dev nextjs.org nodejs.org expressjs.com nestjs.com vite.dev
    typescriptlang.org tailwindcss.com getbootstrap.com jquery.com
    go.dev gobyexample.com kotlinlang.org developer.android.com developer.apple.com swift.org
    dart.dev flutter.dev docs.flutter.dev firebase.google.com reactnative.dev
    djangoproject.com fastapi.tiangolo.com flask.palletsprojects.com laravel.com php.net
    spring.io dotnet.microsoft.com
    postgresql.org postgresqltutorial.com sqlbolt.com sqlite.org dev.mysql.com redis.io
    mongodb.com learn.mongodb.com graphql.org jwt.io rabbitmq.com
    docker.com docs.docker.com kubernetes.io terraform.io developer.hashicorp.com
    git-scm.com docs.github.com skills.github.com github.com docs.gitlab.com about.gitlab.com
    jenkins.io grafana.com linuxjourney.com linuxcommand.org
    playwright.dev cypress.io selenium.dev jestjs.io learning.postman.com
    scrum.org atlassian.com help.figma.com figma.com tableau.com pandas.pydata.org numpy.org
  )

  @doc "Sites a suggested course may link to."
  def free_learning_sites, do: @free_learning_sites

  @doc """
  The YouTube video or playlist a URL points at, as `{:video, id}` or
  `{:playlist, id}`, or `nil` when it isn't one.
  """
  @spec youtube(String.t()) :: {:video | :playlist, String.t()} | nil
  def youtube(url) when is_binary(url) do
    uri = URI.parse(url)
    query = URI.decode_query(uri.query || "")

    case {host(uri), uri.path || "/"} do
      {"youtu.be", "/" <> id} -> video(id)
      {yt, "/watch"} when yt in ["youtube.com", "youtube-nocookie.com"] -> video(query["v"])
      {yt, "/playlist"} when yt in ["youtube.com", "youtube-nocookie.com"] -> playlist(query["list"])
      {yt, "/" <> path} when yt in ["youtube.com", "youtube-nocookie.com"] -> embedded(path)
      _ -> nil
    end
  end

  def youtube(_url), do: nil

  defp embedded(path) do
    case String.split(path, "/") do
      [kind, id | _] when kind in ["embed", "shorts", "live"] -> video(id)
      _ -> nil
    end
  end

  defp video(id) when is_binary(id), do: if(id =~ ~r/^[\w-]{11}$/, do: {:video, id})
  defp video(_id), do: nil

  defp playlist(id) when is_binary(id), do: if(id =~ ~r/^[\w-]{10,64}$/, do: {:playlist, id})
  defp playlist(_id), do: nil

  @doc "True for https links to a site on the free-learning allowlist (subdomains included)."
  @spec allowed?(String.t()) :: boolean()
  def allowed?(url) when is_binary(url) do
    case URI.parse(url) do
      %URI{scheme: "https", host: host} when is_binary(host) ->
        host = String.downcase(host)
        Enum.any?(@free_learning_sites, &(host == &1 or String.ends_with?(host, "." <> &1)))

      _ ->
        false
    end
  end

  def allowed?(_url), do: false

  @doc "The page a YouTube video or playlist lives on."
  def watch_url(:video, id), do: "https://www.youtube.com/watch?v=#{id}"
  def watch_url(:playlist, id), do: "https://www.youtube.com/playlist?list=#{id}"

  @doc "The privacy-enhanced embed URL, loaded only when the learner presses play."
  def embed_url(:video, id), do: "https://www.youtube-nocookie.com/embed/#{id}?autoplay=1&rel=0"
  def embed_url(:playlist, id), do: "https://www.youtube-nocookie.com/embed/videoseries?list=#{id}&autoplay=1&rel=0"

  @doc "YouTube's own thumbnail for a video."
  def thumbnail_url(id), do: "https://i.ytimg.com/vi/#{id}/hqdefault.jpg"

  @doc "Search queries for a skill and level when no AI wrote any."
  @spec default_queries(String.t(), pos_integer()) :: [String.t()]
  def default_queries(skill, level) when level <= 2, do: ["#{skill} full course for beginners", "#{skill} tutorial"]
  def default_queries(skill, _level), do: ["#{skill} advanced tutorial", "#{skill} project tutorial"]

  @doc "Search links on free-learning sites. They always work, so every slideshow ends with them."
  @spec search_items(String.t(), [String.t()]) :: [Item.t()]
  def search_items(skill, [query | _]) do
    [
      search("Search YouTube: “#{query}”", "YouTube", "https://www.youtube.com/results", search_query: query),
      search("Free #{skill} courses on Class Central", "Class Central", "https://www.classcentral.com/search", q: skill),
      search("#{skill} guides on freeCodeCamp", "freeCodeCamp", "https://www.freecodecamp.org/news/search/", query: skill)
    ]
  end

  defp search(title, provider, base, params),
    do: %Item{kind: :search, title: title, provider: provider, url: base <> "?" <> URI.encode_query(params)}

  defp host(%URI{host: host}) when is_binary(host) do
    host |> String.downcase() |> String.replace_prefix("www.", "") |> String.replace_prefix("m.", "")
  end

  defp host(_uri), do: nil
end
