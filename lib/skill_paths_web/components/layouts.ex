defmodule SkillPathsWeb.Layouts do
  @moduledoc """
  This module holds layouts and related functionality
  used by your application.
  """
  use SkillPathsWeb, :html

  # Embed all files in layouts/* within this module.
  # The default root.html.heex file contains the HTML
  # skeleton of your application, namely HTML headers
  # and other static content.
  embed_templates "layouts/*"

  @doc """
  Renders your app layout.

  This function is typically invoked from every template,
  and it often contains your application menu, sidebar,
  or similar.

  ## Examples

      <Layouts.app flash={@flash}>
        <h1>Content</h1>
      </Layouts.app>

  """
  attr :flash, :map, required: true, doc: "the map of flash messages"

  attr :llm, :map,
    default: %{statuses: [], preferred: nil, simulation?: false},
    doc: "AI provider state assigned by SkillPathsWeb.LLMHooks"

  slot :inner_block, required: true

  def app(assigns) do
    ~H"""
    <header class="sticky top-0 z-30 border-b border-base-300 bg-base-100/90 backdrop-blur">
      <div class="mx-auto flex max-w-5xl items-center gap-4 px-4 py-3 sm:px-6">
        <.link navigate={~p"/"} class="flex items-center gap-2 font-semibold tracking-tight">
          <span class="grid size-8 place-items-center rounded-lg bg-primary text-primary-content">
            <.icon name="hero-map" class="size-5" />
          </span>
          SkillPaths
        </.link>
        <div class="ml-auto flex items-center gap-3">
          <.ai_menu
            statuses={@llm.statuses}
            preferred={@llm.preferred}
            simulation?={@llm.simulation?}
          />
          <.theme_toggle />
        </div>
      </div>
    </header>

    <main class="px-4 py-8 sm:px-6">
      <div class="mx-auto max-w-5xl space-y-6">
        {render_slot(@inner_block)}
      </div>
    </main>

    <.flash_group flash={@flash} />
    """
  end

  attr :statuses, :list, required: true
  attr :preferred, :atom, default: nil
  attr :simulation?, :boolean, default: false

  defp ai_menu(assigns) do
    assigns = assign(assigns, :active, Enum.find(assigns.statuses, &(&1.name == assigns.preferred)))

    ~H"""
    <details id="ai-menu" class="relative">
      <summary class="flex cursor-pointer list-none items-center gap-2 rounded-full border border-base-300 px-3 py-1.5 text-sm hover:bg-base-200">
        <.status_dot state={(@active && @active.state) || :disabled} />
        <span :if={@active}>AI: {@active.label}</span>
        <span :if={!@active} class="opacity-70">AI: offline mode</span>
        <.icon name="hero-chevron-down-micro" class="size-4 opacity-60" />
      </summary>
      <div class="fixed inset-x-2 top-16 max-h-[80vh] sm:absolute sm:inset-x-auto sm:top-auto sm:right-0 sm:mt-2 sm:w-[26rem] overflow-y-auto rounded-box border border-base-300 bg-base-100 p-3 shadow-xl">
        <p class="mb-2 text-xs opacity-70">
          The provider marked <em>first</em> is tried first. If it fails, free providers are tried
          before paid ones, and any configured key that works takes over. Without any key, every
          feature still works offline.
        </p>
        <button id="ai-check" type="button" class="btn btn-sm btn-block mb-3" phx-click="llm:check">
          <.icon name="hero-signal" class="size-4" /> Check which keys work
        </button>
        <%= for {tier, heading} <- [free: "Free tiers", paid: "Paid (needs API credits)"] do %>
          <h3 class="mb-1 mt-2 text-xs font-semibold uppercase tracking-wide opacity-60">
            {heading}
          </h3>
          <ul class="space-y-2">
            <li
              :for={status <- Enum.filter(@statuses, &(&1.tier == tier))}
              id={"ai-provider-#{status.name}"}
              class="rounded-lg border border-base-300 p-2"
            >
              <div class="flex items-center gap-2">
                <.status_dot state={status.state} />
                <span class="font-medium">{status.label}</span>
                <span class="truncate text-xs opacity-60">{status.model}</span>
                <span :if={status.name == @preferred} class="badge badge-primary badge-sm ml-auto">
                  first
                </span>
                <button
                  :if={status.state != :disabled and status.name != @preferred}
                  type="button"
                  class="btn btn-ghost btn-xs ml-auto"
                  phx-click="llm:prefer"
                  phx-value-provider={status.name}
                >
                  Use first
                </button>
              </div>
              <p class="mt-1 text-xs opacity-70">
                {status_text(status)}
              </p>
              <form
                :if={@simulation? and status.state != :disabled}
                id={"simulate-#{status.name}"}
                phx-change="llm:simulate"
                class="mt-1 flex items-center gap-2 text-xs"
              >
                <input type="hidden" name="provider" value={status.name} />
                <label for={"simulate-#{status.name}-mode"} class="opacity-70">Simulate failure</label>
                <select
                  id={"simulate-#{status.name}-mode"}
                  name="mode"
                  class="select select-xs w-36"
                >
                  {Phoenix.HTML.Form.options_for_select(
                    [
                      {"none", ""},
                      {"timeout", "timeout"},
                      {"rate limit (429)", "rate_limit"},
                      {"bad output", "bad_output"},
                      {"server error", "server_error"}
                    ],
                    to_string(status.simulate)
                  )}
                </select>
              </form>
            </li>
          </ul>
        <% end %>
        <button
          :if={@simulation?}
          type="button"
          class="btn btn-ghost btn-xs mt-2"
          phx-click="llm:reset"
        >
          Reset circuit breakers & simulations
        </button>
      </div>
    </details>
    """
  end

  defp status_text(%{state: :disabled}), do: "Not configured: add its key to .env to enable it."

  defp status_text(%{state: :cooling_down, cooldown_ms: ms, last_error: error}),
    do: "Resting for #{div(ms, 1000) + 1}s after it #{error}."

  defp status_text(%{simulate: mode}) when not is_nil(mode), do: "Ready, but simulating: #{mode}."
  defp status_text(%{working: true}), do: "Working: the key is verified."
  defp status_text(%{working: false, last_error: error}), do: "Key set, but the last call failed: it #{error}."
  defp status_text(_status), do: "Key set, not checked yet."

  attr :state, :atom, required: true

  defp status_dot(assigns) do
    ~H"""
    <span class={[
      "inline-block size-2.5 shrink-0 rounded-full",
      @state == :ok && "bg-success",
      @state == :cooling_down && "bg-warning animate-pulse",
      @state == :disabled && "bg-base-300"
    ]} />
    """
  end

  @doc """
  Shows the flash group with standard titles and content.

  ## Examples

      <.flash_group flash={@flash} />
  """
  attr :flash, :map, required: true, doc: "the map of flash messages"
  attr :id, :string, default: "flash-group", doc: "the optional id of flash container"

  def flash_group(assigns) do
    ~H"""
    <div id={@id} aria-live="polite">
      <.flash kind={:info} flash={@flash} />
      <.flash kind={:error} flash={@flash} />

      <.flash
        id="client-error"
        kind={:error}
        title={gettext("We can't find the internet")}
        phx-disconnected={
          show(".phx-client-error #client-error")
          |> JS.remove_attribute("hidden", to: ".phx-client-error #client-error")
        }
        phx-connected={hide("#client-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>

      <.flash
        id="server-error"
        kind={:error}
        title={gettext("Something went wrong!")}
        phx-disconnected={
          show(".phx-server-error #server-error")
          |> JS.remove_attribute("hidden", to: ".phx-server-error #server-error")
        }
        phx-connected={hide("#server-error") |> JS.set_attribute({"hidden", ""})}
        hidden
      >
        {gettext("Attempting to reconnect")}
        <.icon name="hero-arrow-path" class="ml-1 size-3 motion-safe:animate-spin" />
      </.flash>
    </div>
    """
  end

  @doc """
  Provides dark vs light theme toggle based on themes defined in app.css.

  See <head> in root.html.heex which applies the theme before page load.
  """
  def theme_toggle(assigns) do
    ~H"""
    <div class="card relative flex flex-row items-center border-2 border-base-300 bg-base-300 rounded-full">
      <div class="absolute w-1/3 h-full rounded-full border-1 border-base-200 bg-base-100 brightness-200 left-0 [[data-theme=light]_&]:left-1/3 [[data-theme=dark]_&]:left-2/3 [[data-theme-source=system]_&]:!left-0 transition-[left]" />

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="system"
      >
        <.icon name="hero-computer-desktop-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="light"
      >
        <.icon name="hero-sun-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>

      <button
        class="flex p-2 cursor-pointer w-1/3"
        phx-click={JS.dispatch("phx:set-theme")}
        data-phx-theme="dark"
      >
        <.icon name="hero-moon-micro" class="size-4 opacity-75 hover:opacity-100" />
      </button>
    </div>
    """
  end
end
