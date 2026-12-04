defmodule SkillPaths.Courses.LinkCheck do
  @moduledoc """
  Checks that a suggested course page really exists. Only links on the
  free-learning allowlist are fetched (see `Courses.Links`), redirects are
  followed only while they stay on the allowlist, and timeouts are short.
  A HEAD request is tried first; sites that refuse HEAD get a GET.
  """

  alias SkillPaths.Courses.HTTP
  alias SkillPaths.Courses.Links

  @user_agent "Mozilla/5.0 (compatible; SkillPaths link check)"
  @max_redirects 5

  @doc "True when the allowlisted URL answers 2xx."
  @spec reachable?(String.t(), keyword()) :: boolean()
  def reachable?(url, opts \\ []) do
    case status(:head, url, opts, @max_redirects) do
      status when status in 200..299 -> true
      status when status in [403, 405, 501] -> status(:get, url, opts, @max_redirects) in 200..299
      _ -> false
    end
  end

  defp status(method, url, opts, redirects_left) do
    if Links.allowed?(url) do
      opts
      |> HTTP.req()
      |> Req.request(
        method: method,
        url: url,
        redirect: false,
        decode_body: false,
        headers: [{"user-agent", @user_agent}]
      )
      |> follow(method, url, opts, redirects_left)
    else
      :not_allowed
    end
  end

  defp follow({:ok, %Req.Response{status: status} = response}, method, url, opts, left)
       when status in [301, 302, 303, 307, 308] and left > 0 do
    case Req.Response.get_header(response, "location") do
      [location | _] -> status(method, url |> URI.merge(location) |> URI.to_string(), opts, left - 1)
      [] -> status
    end
  end

  defp follow({:ok, %Req.Response{status: status}}, _method, _url, _opts, _left), do: status
  defp follow({:error, _exception}, _method, _url, _opts, _left), do: :unreachable
end
