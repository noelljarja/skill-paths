defmodule SkillPaths.Application do
  # See https://elixir.hexdocs.pm/Application.html
  # for more information on OTP Applications
  @moduledoc false

  use Application

  @impl true
  def start(_type, _args) do
    children = [
      SkillPathsWeb.Telemetry,
      SkillPaths.Repo,
      {Ecto.Migrator, repos: Application.fetch_env!(:skill_paths, :ecto_repos), skip: skip_migrations?()},
      {DNSCluster, query: Application.get_env(:skill_paths, :dns_cluster_query) || :ignore},
      {Phoenix.PubSub, name: SkillPaths.PubSub},
      # LLM calls run as unlinked tasks under this supervisor, so a hung or
      # crashing provider call can't take a LiveView down with it.
      {Task.Supervisor, name: SkillPaths.LLM.TaskSupervisor},
      SkillPaths.LLM.Health,
      SkillPaths.LLM.Settings,
      SkillPaths.Jobs.Cache,
      # Start to serve requests, typically the last entry
      SkillPathsWeb.Endpoint
    ]

    # See https://elixir.hexdocs.pm/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: SkillPaths.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    SkillPathsWeb.Endpoint.config_change(changed, removed)
    :ok
  end

  defp skip_migrations? do
    # By default, sqlite migrations are run when using a release
    System.get_env("RELEASE_NAME") == nil
  end
end
