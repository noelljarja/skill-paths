defmodule SkillPathsWeb.LLMHooks do
  @moduledoc """
  `on_mount` hook shared by every page: assigns the AI provider status shown
  in the header and handles its controls (preferred provider, failure
  simulation, reset) in one place, via `attach_hook/4`. LiveViews don't
  have to repeat any of it.
  """
  import Phoenix.Component, only: [assign: 2]
  import Phoenix.LiveView

  alias SkillPaths.LLM
  alias SkillPaths.LLM.Health
  alias SkillPaths.LLM.Settings

  def on_mount(:default, _params, _session, socket) do
    if connected?(socket), do: Phoenix.PubSub.subscribe(SkillPaths.PubSub, Health.topic())

    socket =
      socket
      |> assign_llm()
      |> attach_hook(:llm_events, :handle_event, &handle_event/3)
      |> attach_hook(:llm_info, :handle_info, &handle_info/2)

    {:cont, socket}
  end

  defp assign_llm(socket) do
    assign(socket,
      llm: %{
        statuses: LLM.statuses(),
        preferred: Settings.preferred(),
        simulation?: LLM.simulation_allowed?()
      }
    )
  end

  defp handle_event("llm:prefer", %{"provider" => name}, socket) do
    with %{name: provider} <- Enum.find(LLM.enabled_providers(), &(to_string(&1.name) == name)) do
      Settings.prefer(provider)
    end

    {:halt, assign_llm(socket)}
  end

  defp handle_event("llm:simulate", %{"provider" => name, "mode" => mode}, socket) do
    if LLM.simulation_allowed?() do
      with %{name: provider} <- Enum.find(LLM.providers(), &(to_string(&1.name) == name)) do
        Health.simulate(provider, Enum.find(Health.simulations(), &(to_string(&1) == mode)))
      end
    end

    {:halt, assign_llm(socket)}
  end

  defp handle_event("llm:reset", _params, socket) do
    Health.reset()
    {:halt, assign_llm(socket)}
  end

  defp handle_event("llm:check", _params, socket) do
    message =
      case LLM.check_providers() do
        0 -> "No provider is configured yet. Add a key to .env and restart."
        count -> "Checking #{count} provider(s). Results appear in the AI menu as they arrive."
      end

    {:halt, put_flash(socket, :info, message)}
  end

  defp handle_event(_event, _params, socket), do: {:cont, socket}

  defp handle_info({:llm_health, _status}, socket), do: {:halt, assign_llm(socket)}
  defp handle_info({:llm_preferred, _name}, socket), do: {:halt, assign_llm(socket)}
  defp handle_info(_message, socket), do: {:cont, socket}
end
