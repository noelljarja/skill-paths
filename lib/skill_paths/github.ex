defmodule SkillPaths.GitHub do
  @moduledoc """
  Starting a profile from a GitHub account: validate the profile link,
  fetch the public data (`GitHub.Client`), then read skills from it, with
  AI (`Agent.GitHubReader`) or without (`GitHub.Scan`).
  """

  alias SkillPaths.GitHub.Client
  alias SkillPaths.GitHub.Scan
  alias SkillPaths.Profiles.Links

  @type repo :: %{
          name: String.t(),
          description: String.t() | nil,
          topics: [String.t()],
          language: String.t() | nil,
          languages: %{String.t() => non_neg_integer()},
          stars: non_neg_integer(),
          pushed_at: String.t() | nil,
          branch: String.t(),
          manifests: %{String.t() => String.t()},
          readme: String.t() | nil
        }

  @type data :: %{login: String.t(), name: String.t() | nil, bio: String.t() | nil, repos: [repo()]}
  @type error :: Client.error() | {:invalid_url, String.t()}

  @doc """
  Fetches the public data behind a GitHub profile link. `readmes: true` also
  fetches README excerpts (for AI reading); `:req_options` go to Req.
  """
  @spec fetch(String.t(), keyword()) :: {:ok, data()} | {:error, error()}
  def fetch(url, opts \\ []) do
    case Links.github(url) do
      {:ok, _url, username} -> Client.fetch(username, opts)
      {:error, message} -> {:error, {:invalid_url, message}}
    end
  end

  @doc "Skills read from the data without AI."
  defdelegate scan(data), to: Scan, as: :read

  @doc "The optional `GITHUB_TOKEN`, or `nil`."
  @spec token() :: String.t() | nil
  def token, do: Keyword.get(config(), :token)

  @doc false
  def config, do: Application.get_env(:skill_paths, __MODULE__, [])

  @doc "A message for the learner."
  @spec describe_error(error()) :: String.t()
  def describe_error({:invalid_url, message}), do: message
  def describe_error(:not_found), do: "No GitHub account has that username. Check the link."

  def describe_error({:rate_limited, %DateTime{} = reset_at}) do
    "GitHub's limit for requests without a key is used up until #{Calendar.strftime(reset_at, "%H:%M")} UTC. " <>
      "Try again then, or set GITHUB_TOKEN to raise the limit."
  end

  def describe_error({:rate_limited, nil}) do
    "GitHub is limiting requests right now. Try again in a few minutes, or set GITHUB_TOKEN to raise the limit."
  end

  def describe_error(:unreachable), do: "GitHub couldn't be reached. Check the connection and try again."
end
