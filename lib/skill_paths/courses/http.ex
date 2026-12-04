defmodule SkillPaths.Courses.HTTP do
  @moduledoc """
  Shared Req setup for course lookups: short timeouts and no retries (a slow
  link is simply left out), plus `req_options` from config, which tests use
  to plug in `Req.Test` stubs instead of the network.
  """

  @doc "A Req request with the course-lookup defaults and any extra options."
  @spec req(keyword()) :: Req.Request.t()
  def req(opts \\ []) do
    [retry: false, receive_timeout: 6_000, connect_options: [timeout: 4_000]]
    |> Req.new()
    |> Req.merge(Keyword.get(config(), :req_options, []))
    |> Req.merge(Keyword.get(opts, :req_options, []))
  end

  @doc "The optional YouTube Data API key (`YOUTUBE_API_KEY`)."
  @spec youtube_api_key() :: String.t() | nil
  def youtube_api_key, do: Keyword.get(config(), :youtube_api_key)

  defp config, do: Application.get_env(:skill_paths, SkillPaths.Courses, [])
end
