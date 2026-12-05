defmodule SkillPathsWeb.ProfileLive.FromGitHub do
  @moduledoc """
  Creates a profile from a GitHub account. The learner gives their profile
  link (validated as they type) and picks AI reading or reading without AI;
  either way the public repos are fetched from GitHub, and the learner
  reviews the skills found before anything is saved.
  """
  use SkillPathsWeb, :live_view

  alias SkillPaths.Agent.GitHubReader
  alias SkillPaths.Agent.Result
  alias SkillPaths.GitHub
  alias SkillPaths.LLM
  alias SkillPaths.Profiles.Links
  alias SkillPathsWeb.ProfileLive.Review

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: "New profile from GitHub", ai?: LLM.available?())
     |> assign(mode: if(LLM.available?(), do: :ai, else: :offline))
     |> assign_link("", false)
     |> Review.reset()}
  end

  # The link form; errors show once something has been typed or submitted.
  defp assign_link(socket, url, show_errors?) do
    errors =
      case Links.github(url) do
        {:error, message} when show_errors? -> [url: {message, []}]
        _valid_or_hidden -> []
      end

    assign(socket, :link_form, to_form(%{"url" => url}, as: :github, errors: errors))
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} llm={@llm}>
      <.link
        navigate={~p"/"}
        class="inline-flex items-center gap-1 text-sm opacity-70 hover:opacity-100"
      >
        <.icon name="hero-arrow-left-micro" class="size-4" /> All profiles
      </.link>
      <section class="space-y-1">
        <h1 class="text-2xl font-semibold tracking-tight">New profile from GitHub</h1>
        <p class="max-w-2xl opacity-75">
          Give your GitHub profile link. SkillPaths looks at your public repositories, and you
          check the skills it finds before the profile is created.
        </p>
      </section>

      <.link_step
        :if={@step == :upload}
        form={@link_form}
        mode={@mode}
        ai?={@ai?}
        reading?={@reading?}
      />
      <Review.review_step
        :if={@step == :review}
        id="github"
        form={@form}
        found={@found}
        picks={@picks}
        result={@result}
        mode={@mode}
        quote_evidence={false}
        offline_note="Read without AI: only the languages, dependencies and topics of your public repos count, and the levels are rough guesses. AI reading is more accurate. Check the list before you create the profile."
        fallback_note="No AI provider answered, so the skills below were read without AI, which is less accurate: check them closely."
        empty_note="No skills from the skill list were found in your public repositories. You can still create the profile and add skills by hand."
        again_label="Use another account"
      />
    </Layouts.app>
    """
  end

  attr :form, :any, required: true
  attr :mode, :atom, required: true
  attr :ai?, :boolean, required: true
  attr :reading?, :boolean, required: true

  defp link_step(assigns) do
    ~H"""
    <.form
      for={@form}
      id="github-form"
      phx-change="link_change"
      phx-submit="read"
      class="space-y-4 rounded-box border border-base-300 p-4"
    >
      <.input
        field={@form[:url]}
        type="text"
        inputmode="url"
        label="GitHub profile link"
        placeholder="https://github.com/your-username"
        autocomplete="url"
        required
      />

      <fieldset class="space-y-2">
        <legend class="mb-1 text-sm font-semibold">How should it be read?</legend>
        <label class={["flex gap-3 rounded-lg border border-base-300 p-3", !@ai? && "opacity-50"]}>
          <input
            type="radio"
            name="mode"
            value="ai"
            class="radio radio-sm mt-0.5"
            checked={@mode == :ai}
            disabled={!@ai?}
          />
          <span>
            <span class="font-medium">Read with AI</span>
            <span class="badge badge-primary badge-sm ml-1">more accurate</span>
            <span class="block text-sm opacity-75">
              Also reads your READMEs, so it finds skills your projects show without naming them,
              and judges levels from how much and how recently you use each one. Your public repo
              details go to the AI provider shown in the header.
            </span>
            <span :if={!@ai?} class="block text-sm text-warning">
              No AI key is configured, so only reading without AI is available.
            </span>
          </span>
        </label>
        <label class="flex gap-3 rounded-lg border border-base-300 p-3">
          <input
            type="radio"
            name="mode"
            value="offline"
            class="radio radio-sm mt-0.5"
            checked={@mode == :offline}
          />
          <span>
            <span class="font-medium">Without AI</span>
            <span class="badge badge-warning badge-sm ml-1">less accurate</span>
            <span class="block text-sm opacity-75">
              Uses only the languages, dependencies and topics of your public repos, and guesses
              levels from how widely you use them. Nothing goes to an AI provider.
            </span>
          </span>
        </label>
      </fieldset>

      <p class="text-xs opacity-60">
        Either way, SkillPaths contacts GitHub to read your public data (no sign-in, nothing
        private). Only the skills you confirm are saved.
      </p>

      <button
        id="github-read"
        type="submit"
        class="btn btn-primary w-full sm:w-auto"
        disabled={@reading?}
      >
        <.spinner :if={@reading?} />
        <.icon :if={!@reading?} name="hero-magnifying-glass" class="size-4" />
        {if @reading?, do: "Reading your repositories…", else: "Read GitHub"}
      </button>
    </.form>
    """
  end

  @impl true
  def handle_event("link_change", params, socket) do
    url = get_in(params, ["github", "url"]) || ""
    {:noreply, socket |> assign(:mode, mode(params, socket)) |> assign_link(url, String.trim(url) != "")}
  end

  def handle_event("read", params, socket) do
    url = get_in(params, ["github", "url"]) || ""
    mode = mode(params, socket)
    socket = socket |> assign(:mode, mode) |> assign_link(url, true)

    case Links.github(url) do
      {:ok, normalized, _username} ->
        prefer = socket.assigns.llm.preferred

        {:noreply,
         socket
         |> assign(:reading?, true)
         |> start_async(:read_github, fn -> {normalized, read(normalized, mode, prefer)} end)}

      {:error, _message} ->
        {:noreply, socket}
    end
  end

  def handle_event("review_change", params, socket), do: {:noreply, Review.change(socket, params)}

  def handle_event("create", params, socket) do
    case Review.create(socket, params) do
      {:ok, profile, count} ->
        {:noreply,
         socket
         |> put_flash(:info, "Profile created with #{count} skills from GitHub. Check them, then set a goal.")
         |> push_navigate(to: ~p"/profiles/#{profile}")}

      {:error, socket} ->
        {:noreply, socket}
    end
  end

  def handle_event("start_over", _params, socket), do: {:noreply, socket |> Review.reset() |> assign_link("", false)}

  # The radio is disabled without a key, but never trust the client on it.
  defp mode(%{"mode" => "ai"}, %{assigns: %{ai?: true}}), do: :ai
  defp mode(%{"mode" => _}, _socket), do: :offline
  defp mode(_params, socket), do: socket.assigns.mode

  defp read(url, mode, prefer) do
    with {:ok, data} <- GitHub.fetch(url, readmes: mode == :ai) do
      case mode do
        :ai -> {:ok, GitHubReader.read(data, prefer: prefer)}
        :offline -> {:ok, %Result{value: GitHub.scan(data), source: :offline}}
      end
    end
  end

  @impl true
  def handle_async(:read_github, {:ok, {url, {:ok, %Result{} = result}}}, socket) do
    {:noreply, Review.assign_review(socket, result, %{"github_url" => url})}
  end

  def handle_async(:read_github, {:ok, {_url, {:error, reason}}}, socket) do
    {:noreply, socket |> assign(:reading?, false) |> put_flash(:error, GitHub.describe_error(reason))}
  end

  def handle_async(:read_github, {:exit, _reason}, socket) do
    {:noreply,
     socket
     |> assign(:reading?, false)
     |> put_flash(:error, "Reading GitHub failed unexpectedly. Try again, or read without AI.")}
  end
end
