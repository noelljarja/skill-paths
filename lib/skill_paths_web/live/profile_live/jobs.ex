defmodule SkillPathsWeb.ProfileLive.Jobs do
  @moduledoc """
  Tab 4: worldwide remote jobs. Locked until every path step is done (not
  skipped); then a "Join Proxify" button and jobs from public APIs, matched
  to the learner's skills without AI.
  """
  use SkillPathsWeb, :live_view

  alias SkillPaths.Jobs
  alias SkillPaths.Jobs.Job
  alias SkillPaths.Paths
  alias SkillPaths.Profiles
  alias SkillPaths.Skills

  on_mount {SkillPathsWeb.ProfileAccess, :require_unlocked}

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    profile = Profiles.get_profile!(id)
    path = Paths.get_active_path(profile.id)

    socket =
      assign(socket,
        profile: profile,
        page_title: "#{profile.name} · Jobs",
        path: path,
        unlocked?: Jobs.unlocked?(path),
        found: nil,
        loading?: false
      )

    {:ok, if(connected?(socket) and socket.assigns.unlocked?, do: load_jobs(socket), else: socket)}
  end

  defp load_jobs(%{assigns: %{profile: profile, path: path}} = socket) do
    socket |> assign(:loading?, true) |> start_async(:jobs, fn -> Jobs.find(profile, path) end)
  end

  @impl true
  def handle_async(:jobs, {:ok, found}, socket), do: {:noreply, assign(socket, found: found, loading?: false)}

  def handle_async(:jobs, {:exit, _reason}, socket) do
    {:noreply,
     assign(socket, found: %{results: [], answered: [], failed: [:remotive, :jobicy, :himalayas]}, loading?: false)}
  end

  @impl true
  def handle_event("retry", _params, socket), do: {:noreply, load_jobs(socket)}

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} llm={@llm}>
      <.profile_header profile={@profile} active={:jobs} />

      <.locked :if={!@unlocked?} profile={@profile} path={@path} />

      <div :if={@unlocked?} class="space-y-5">
        <a
          id="join-proxify"
          href={Jobs.proxify_url()}
          target="_blank"
          rel="noopener noreferrer"
          class="btn btn-primary btn-lg h-auto w-full flex-col gap-0 py-4 text-xl"
        >
          <span class="inline-flex items-center gap-2">
            <.icon name="hero-rocket-launch" class="size-6" /> Join Proxify
          </span>
          <span class="text-sm font-normal opacity-90">
            Work remotely with top companies, matched to your skills
          </span>
        </a>

        <section class="space-y-1">
          <h2 class="text-lg font-semibold">Worldwide remote jobs for your skills</h2>
          <p id="jobs-note" class="text-sm opacity-75">
            Open to applicants anywhere, matched to your skill profile without AI.
            <span :if={@found && @found.answered != []}>
              From {Enum.map_join(@found.answered, ", ", &Job.source_name/1)}.
            </span>
            <span :if={@found && @found.failed != []} class="text-warning">
              {Enum.map_join(@found.failed, ", ", &Job.source_name/1)} didn't answer.
            </span>
          </p>
        </section>

        <p :if={@loading?} id="jobs-loading" class="flex items-center gap-2 text-sm opacity-75">
          <.spinner /> Searching job boards…
        </p>

        <div
          :if={@found && @found.results == [] && !@loading?}
          id="jobs-empty"
          class="space-y-2 rounded-box border border-dashed border-base-300 p-6 text-center"
        >
          <p :if={@found.answered == []}>The job boards couldn't be reached right now.</p>
          <p :if={@found.answered != []}>
            No worldwide remote job matches your skills right now. New jobs arrive daily.
          </p>
          <button type="button" class="btn btn-sm" phx-click="retry">Try again</button>
        </div>

        <ul :if={@found && @found.results != []} id="jobs" class="space-y-3">
          <.job_card :for={result <- @found.results} result={result} />
        </ul>

        <p class="text-xs opacity-60">
          Jobs from <a href={Job.source_url(:remotive)} target="_blank" rel="noopener" class="link">Remotive</a>,
          <a href={Job.source_url(:jobicy)} target="_blank" rel="noopener" class="link">Jobicy</a>
          and <a href={Job.source_url(:himalayas)} target="_blank" rel="noopener" class="link">Himalayas</a>,
          refreshed every few hours. Remotive lists jobs a day after they're posted.
        </p>
      </div>
    </Layouts.app>
    """
  end

  attr :profile, :any, required: true
  attr :path, :any, required: true

  defp locked(assigns) do
    assigns = assign(assigns, :blockers, assigns.path && Jobs.blockers(assigns.path))

    ~H"""
    <section id="jobs-locked" class="space-y-3 rounded-box border border-base-300 p-6 text-center">
      <.icon name="hero-briefcase" class="mx-auto size-10 opacity-60" />
      <h2 class="text-lg font-semibold">Finish your path to see remote jobs</h2>

      <div :if={!@path} class="space-y-2">
        <p class="text-sm opacity-75">Set a goal and build your learning path first.</p>
        <.link navigate={~p"/profiles/#{@profile}/goal"} class="btn btn-primary btn-sm">
          Go to goal & gap
        </.link>
      </div>

      <div :if={@blockers} class="space-y-2">
        <p id="jobs-progress" class="text-sm">
          {@blockers.done} of {@blockers.total} steps finished.
          Mark every step with <span class="font-medium">I finished this</span>
          to unlock worldwide remote jobs that fit your skills.
        </p>
        <progress
          class="progress progress-primary mx-auto block w-full max-w-sm"
          value={@blockers.done}
          max={max(@blockers.total, 1)}
        />
        <div :if={@blockers.skipped != []} id="jobs-skipped" class="text-sm">
          <p class="font-medium">Skipped steps count as unfinished:</p>
          <ul class="opacity-75">
            <li :for={step <- @blockers.skipped}>{step.title}</li>
          </ul>
          <p class="opacity-75">Reopen them on the path and finish them.</p>
        </div>
        <.link navigate={~p"/profiles/#{@profile}/path"} class="btn btn-primary btn-sm">
          Go to learning path
        </.link>
      </div>
    </section>
    """
  end

  attr :result, :map, required: true

  defp job_card(assigns) do
    ~H"""
    <li
      id={"job-#{:erlang.phash2(@result.job.id)}"}
      class="space-y-2 rounded-box border border-base-300 p-4"
    >
      <div class="flex flex-wrap items-start justify-between gap-2">
        <div class="min-w-0">
          <p class="font-semibold">{@result.job.title}</p>
          <p class="text-sm opacity-75">
            {@result.job.company} · {@result.job.location}
            <span :if={@result.job.salary}> · {@result.job.salary}</span>
          </p>
        </div>
        <a
          href={@result.job.url}
          target="_blank"
          rel="noopener"
          class="btn btn-sm btn-outline shrink-0"
        >
          Apply on {Job.source_name(@result.job.source)}
          <.icon name="hero-arrow-top-right-on-square-micro" class="size-4" />
        </a>
      </div>
      <p class="text-sm">
        <span class="font-medium">
          Matches {length(@result.matched)} of {length(@result.matched) + length(@result.missing)} skills:
        </span>
        <span :for={id <- @result.matched} class="badge badge-success badge-sm mr-1">{Skills.name(id)}</span>
      </p>
      <p :if={@result.missing != []} class="text-sm opacity-75">
        Also asks for:
        <span :for={id <- Enum.take(@result.missing, 6)} class="badge badge-ghost badge-sm mr-1">
          {Skills.name(id)}
        </span>
      </p>
      <p :if={@result.learned != []} class="text-xs text-primary">
        <.icon name="hero-sparkles-micro" class="size-4" />
        Uses what you just learned: {Enum.map_join(@result.learned, ", ", &Skills.name/1)}
      </p>
    </li>
    """
  end
end
