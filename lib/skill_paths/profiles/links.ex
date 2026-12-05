defmodule SkillPaths.Profiles.Links do
  @moduledoc """
  Validates and normalises the GitHub profile link on a profile.

  Accepted: `https://github.com/<user>`, with or without `https://` or
  `www.`, a trailing slash, a query or a fragment. The username must follow
  GitHub's rules (1–39 letters, digits and single hyphens, not starting or
  ending with one). Repository links, GitHub's own pages (`/settings`,
  `/topics`…) and other sites are rejected with a message that says why.
  The stored form is always `https://github.com/<user>`.
  """

  @username ~r/^[A-Za-z0-9](?:[A-Za-z0-9]|-(?=[A-Za-z0-9])){0,38}$/

  # Top-level paths that are GitHub pages, not people or organisations.
  @reserved ~w(about account apps blog collections contact customer-stories dashboard enterprise
               events explore features issues join login logout marketplace new notifications
               orgs organizations pricing pulls readme search security settings signup site
               sponsors stars team topics trending)

  @example "https://github.com/octocat"

  @doc """
  `{:ok, normalized_url, username}` for a GitHub profile link, otherwise
  `{:error, message}` for the learner.
  """
  @spec github(String.t() | nil) :: {:ok, String.t(), String.t()} | {:error, String.t()}
  def github(input) when is_binary(input) do
    with {:ok, uri} <- parse(String.trim(input)),
         :ok <- github_host(uri.host) do
      uri.path |> to_string() |> String.split("/", trim: true) |> github_path()
    end
  end

  def github(_input), do: {:error, "Enter your GitHub profile link, like #{@example}."}

  defp parse(""), do: {:error, "Enter your GitHub profile link, like #{@example}."}

  defp parse(input) do
    input = if input =~ ~r{^[a-z][a-z0-9+.-]*://}i, do: input, else: "https://" <> input

    case URI.new(input) do
      {:ok, %URI{scheme: scheme, host: host} = uri} when scheme in ["http", "https"] and is_binary(host) ->
        {:ok, %{uri | host: String.downcase(host)}}

      _ ->
        {:error, "That isn't a valid link. Use your GitHub profile link, like #{@example}."}
    end
  end

  defp github_host(host) when host in ["github.com", "www.github.com"], do: :ok

  defp github_host(host) do
    {:error, "That's a link to #{host}, not GitHub. Use your GitHub profile link, like #{@example}."}
  end

  defp github_path([user]) do
    cond do
      String.downcase(user) in @reserved ->
        {:error, "That's a GitHub page, not a profile. Use your profile link, like #{@example}."}

      user =~ @username ->
        {:ok, "https://github.com/" <> user, user}

      true ->
        {:error, "\"#{String.slice(user, 0, 40)}\" isn't a valid GitHub username."}
    end
  end

  defp github_path([]), do: {:error, "Add your username to the link, like #{@example}."}

  defp github_path([_user, _repo | _rest]) do
    {:error, "That's a repository link. Use your profile link, like #{@example}."}
  end
end
