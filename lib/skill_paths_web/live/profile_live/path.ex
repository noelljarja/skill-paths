defmodule SkillPathsWeb.ProfileLive.Path do
  @moduledoc """
  Capabilities 3 and 4: the learning path and progress through it.

  Shows the ordered steps, highlights what's next, lets the learner check a
  step with the AI coach and mark it done, and, when skills or the goal
  changed, previews how the path would change before saving a new version.
  The AI enricher personalises step content in the background, and each
  open step has a slideshow of free courses and videos (found by the AI,
  checked by the server, and cached per skill and level).
  """
  use SkillPathsWeb, :live_view

  alias SkillPaths.Agent.PathEnricher
  alias SkillPaths.Agent.ProgressCoach
  alias SkillPaths.Agent.Result
  alias SkillPaths.Courses
  alias SkillPaths.Courses.Item
  alias SkillPaths.Courses.Links
  alias SkillPaths.Paths
  alias SkillPaths.Planner
  alias SkillPaths.Profiles
  alias SkillPaths.Progress
  alias SkillPaths.Skills

  on_mount {SkillPathsWeb.ProfileAccess, :require_unlocked}

  @impl true
  def mount(%{"id" => id} = params, _session, socket) do
    socket =
      socket
      |> assign(enriching?: false, enrich_result: nil, finishing: nil)
      |> assign(slides: %{}, playing: nil, finding: MapSet.new())
      |> load(id)

    socket =
      if connected?(socket) and params["enrich"] == "1" and socket.assigns.path,
        do: start_enrich(socket),
        else: socket

    {:ok, maybe_find_next_courses(socket)}
  end

  # The step to work on gets its courses without a click, once: after that
  # they're cached for its skill and level.
  defp maybe_find_next_courses(%{assigns: %{next: %{} = next, courses: courses}} = socket) do
    if connected?(socket) and not Map.has_key?(courses, Courses.key(next)), do: start_find(socket, next), else: socket
  end

  defp maybe_find_next_courses(socket), do: socket

  defp load(socket, id) do
    profile = Profiles.get_profile!(id)
    path = Paths.get_active_path(profile.id)
    diff = Planner.preview_replan(profile, path)

    assign(socket,
      profile: profile,
      page_title: "#{profile.name} · Path",
      path: path,
      progress: path && Paths.progress(path),
      next: path && Paths.next_step(path),
      courses: if(path, do: Courses.lists_for(path.steps), else: %{}),
      diff: diff,
      replan?: path != nil and Planner.changes?(diff)
    )
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} llm={@llm}>
      <.profile_header profile={@profile} active={:path} />

      <section
        :if={!@path}
        id="no-path"
        class="rounded-box border border-dashed border-base-300 p-8 text-center"
      >
        <p class="mb-3 opacity-75">No learning path yet.</p>
        <button
          :if={@diff.added != []}
          id="build-path"
          type="button"
          phx-click="build_path"
          class="btn btn-primary"
        >
          Build my learning path
        </button>
        <.link
          :if={@diff.added == []}
          navigate={~p"/profiles/#{@profile}/goal"}
          class="btn btn-primary"
        >
          Set a goal first
        </.link>
      </section>

      <div :if={@path} class="space-y-6">
        <.replan_banner :if={@replan?} diff={@diff} version={@path.version} />

        <section id="path-summary" class="rounded-box border border-base-300 p-4">
          <div class="flex flex-wrap items-center gap-3">
            <div>
              <h2 class="font-semibold">Learning path · version {@path.version}</h2>
              <p class="text-sm opacity-70">
                {@progress.done} of {@progress.total} steps done · about {@progress.hours_left} hours left
              </p>
            </div>
            <button
              id="enrich-button"
              type="button"
              phx-click="enrich"
              disabled={@enriching? or @next == nil}
              class="btn btn-sm ml-auto"
            >
              <.spinner :if={@enriching?} />
              <.icon :if={!@enriching?} name="hero-sparkles" class="size-4" />
              {if @enriching?, do: "Personalising…", else: "Personalise with AI"}
            </button>
          </div>
          <progress class="progress progress-primary mt-3 w-full" value={@progress.percent} max="100" />
          <div class="mt-2">
            <.source_badge :if={@enrich_result} result={@enrich_result} id="enrich-source" />
            <p :if={!@enrich_result} id="path-source" class="text-xs opacity-70">
              {path_source(@path)}
            </p>
          </div>
        </section>

        <section
          :if={@next == nil and @progress.total > 0}
          id="path-complete"
          class="rounded-box bg-success/15 p-4"
        >
          <p class="font-semibold"><.icon name="hero-trophy" class="size-5" /> Path complete!</p>
          <p class="text-sm">
            Every step is done or skipped. Set a new goal or raise your targets to plan what's next.
          </p>
          <.link
            :if={SkillPaths.Jobs.unlocked?(@path)}
            id="see-jobs"
            navigate={~p"/profiles/#{@profile}/jobs"}
            class="btn btn-success btn-sm mt-2"
          >
            See worldwide remote jobs <.icon name="hero-arrow-right-micro" class="size-4" />
          </.link>
          <p :if={!SkillPaths.Jobs.unlocked?(@path)} class="mt-1 text-xs opacity-75">
            Finish the skipped steps to unlock worldwide remote jobs in tab 4.
          </p>
        </section>

        <ol id="steps" class="space-y-3">
          <li
            :for={step <- @path.steps}
            id={"step-#{step.id}"}
            class={[
              "rounded-box border p-4 transition",
              step.status == :done && "border-base-300 bg-base-200/40",
              step.status == :skipped && "border-base-300 opacity-60",
              @next && step.id == @next.id && "border-primary ring-2 ring-primary/30",
              step.status == :pending && !(@next && step.id == @next.id) && "border-base-300"
            ]}
          >
            <div class="flex flex-wrap items-start gap-3">
              <span class={[
                "grid size-8 shrink-0 place-items-center rounded-full text-sm font-semibold",
                if(step.status == :done, do: "bg-success text-success-content", else: "bg-base-200")
              ]}>
                <.icon :if={step.status == :done} name="hero-check-micro" class="size-4" />
                <span :if={step.status != :done}>{step.position}</span>
              </span>
              <div class="min-w-0 flex-1">
                <div class="flex flex-wrap items-center gap-2">
                  <h3 class="font-medium">{step.title}</h3>
                  <span :if={@next && step.id == @next.id} class="badge badge-primary badge-sm">Next up</span>
                  <span :if={step.status == :skipped} class="badge badge-ghost badge-sm">skipped</span>
                  <span class="ml-auto text-xs opacity-60">~{step.est_hours} h</span>
                </div>
                <p class="mt-1 text-sm">{step.summary}</p>
                <p class="mt-1 text-sm"><span class="font-medium">Project:</span> {step.project}</p>
                <p :if={step.resources != []} class="mt-1 text-xs opacity-70">
                  Resources: {Enum.join(step.resources, " · ")}
                </p>
                <p :if={step.evidence} class="mt-2 rounded-lg bg-base-200 p-2 text-xs">
                  <span class="font-medium">Your note:</span> {step.evidence}
                </p>

                <div class="mt-3 flex flex-wrap gap-2">
                  <button
                    :if={step.status == :pending and @finishing == nil}
                    id={"finish-#{step.id}"}
                    type="button"
                    phx-click="open_finish"
                    phx-value-id={step.id}
                    class="btn btn-primary btn-sm"
                  >
                    I finished this
                  </button>
                  <button
                    :if={step.status == :pending and @finishing == nil}
                    type="button"
                    phx-click="skip"
                    phx-value-id={step.id}
                    class="btn btn-ghost btn-sm"
                  >
                    Skip
                  </button>
                  <button
                    :if={step.status in [:done, :skipped]}
                    type="button"
                    phx-click="reopen"
                    phx-value-id={step.id}
                    class="btn btn-ghost btn-xs"
                  >
                    Reopen
                  </button>
                </div>

                <.finish_panel
                  :if={@finishing && @finishing.step_id == step.id}
                  finishing={@finishing}
                  step={step}
                />

                <.course_slides
                  :if={step.status == :pending}
                  step={step}
                  list={@courses[Courses.key(step)]}
                  index={Map.get(@slides, step.id, 0)}
                  playing?={@playing == step.id}
                  finding?={MapSet.member?(@finding, step.id)}
                />
              </div>
            </div>
          </li>
        </ol>
      </div>
    </Layouts.app>
    """
  end

  attr :diff, :map, required: true
  attr :version, :integer, required: true

  defp replan_banner(assigns) do
    ~H"""
    <section id="replan" class="rounded-box border border-info/40 bg-info/10 p-4">
      <h2 class="font-semibold">
        <.icon name="hero-arrow-path" class="size-5" /> Your goal or skills changed
      </h2>
      <p class="text-sm opacity-80">
        Here's what would change. Completed steps are always kept.
      </p>
      <ul class="mt-2 space-y-1 text-sm">
        <li :for={gap <- @diff.added} class="text-success">
          + Add {Skills.name(gap.skill_id)} ({Skills.level_name(gap.current)} → {Skills.level_name(
            gap.required
          )})
        </li>
        <li :for={{step, gap} <- @diff.changed}>
          ~ {Skills.name(step.skill_id)}: now {Skills.level_name(gap.current)} → {Skills.level_name(
            gap.required
          )}
          <span class="opacity-60">(was {Skills.level_name(step.from_level)} → {Skills.level_name(
            step.to_level
          )})</span>
        </li>
        <li :for={step <- @diff.removed} class="text-error">
          − Remove {Skills.name(step.skill_id)} (no longer needed)
        </li>
      </ul>
      <button
        id="apply-replan"
        type="button"
        phx-click="apply_replan"
        class="btn btn-primary btn-sm mt-3"
      >
        Update to version {@version + 1}
      </button>
    </section>
    """
  end

  attr :step, :map, required: true
  attr :list, :any, default: nil, doc: "the cached Courses.CourseList, if any"
  attr :index, :integer, default: 0
  attr :playing?, :boolean, default: false
  attr :finding?, :boolean, default: false

  defp course_slides(assigns) do
    items = if assigns.list, do: assigns.list.items, else: []
    index = assigns.index |> min(length(items) - 1) |> max(0)
    assigns = assign(assigns, items: items, index: index, item: Enum.at(items, index))

    ~H"""
    <section
      id={"courses-#{@step.id}"}
      class="mt-3 rounded-box border border-base-300 bg-base-200/40 p-3"
    >
      <div class="flex flex-wrap items-center gap-2">
        <h4 class="flex items-center gap-1.5 text-sm font-semibold">
          <.icon name="hero-play-circle" class="size-4" /> Free courses &amp; videos
        </h4>
        <span :if={@items != []} class="text-xs opacity-60">{@index + 1} / {length(@items)}</span>
        <button
          :if={!@list or @finding?}
          id={"find-courses-#{@step.id}"}
          type="button"
          phx-click="find_courses"
          phx-value-id={@step.id}
          class="btn btn-sm ml-auto"
          disabled={@finding?}
        >
          <.spinner :if={@finding?} />
          <.icon :if={!@finding?} name="hero-sparkles" class="size-4" />
          {if @finding?, do: "Searching and checking links…", else: "Find free courses"}
        </button>
      </div>

      <div :if={@item && !@finding?}>
        <.slide item={@item} step_id={@step.id} playing?={@playing?} />

        <nav class="mt-3 flex items-center justify-between gap-2" aria-label="Course slides">
          <button
            type="button"
            phx-click="slide"
            phx-value-id={@step.id}
            phx-value-to={@index - 1}
            disabled={@index == 0}
            class="btn btn-circle btn-sm"
            aria-label="Previous"
          >
            <.icon name="hero-chevron-left-micro" class="size-4" />
          </button>
          <div class="flex flex-wrap justify-center">
            <button
              :for={{item, i} <- Enum.with_index(@items)}
              type="button"
              phx-click="slide"
              phx-value-id={@step.id}
              phx-value-to={i}
              class="p-1"
              aria-label={"Slide #{i + 1}: #{item.title}"}
            >
              <span class={[
                "block size-2 rounded-full",
                if(i == @index, do: "bg-primary", else: "bg-base-300")
              ]} />
            </button>
          </div>
          <button
            type="button"
            phx-click="slide"
            phx-value-id={@step.id}
            phx-value-to={@index + 1}
            disabled={@index >= length(@items) - 1}
            class="btn btn-circle btn-sm"
            aria-label="Next"
          >
            <.icon name="hero-chevron-right-micro" class="size-4" />
          </button>
        </nav>

        <p class="mt-2 text-xs opacity-60">
          {@list.source}. AI suggestions are shown only after their links were checked.
          <button type="button" phx-click="find_courses" phx-value-id={@step.id} class="link">
            Search again
          </button>
        </p>
      </div>
    </section>
    """
  end

  attr :item, Item, required: true
  attr :step_id, :integer, required: true
  attr :playing?, :boolean, default: false

  defp slide(assigns) do
    ~H"""
    <div class="mt-2" id={"slide-#{@step_id}"}>
      <div
        :if={Item.embedded?(@item)}
        class="relative aspect-video overflow-hidden rounded-lg bg-black"
      >
        <iframe
          :if={@playing?}
          src={Links.embed_url(@item.kind, @item.youtube_id)}
          title={@item.title}
          class="absolute inset-0 size-full"
          allow="accelerometer; autoplay; clipboard-write; encrypted-media; gyroscope; picture-in-picture; web-share"
          referrerpolicy="strict-origin-when-cross-origin"
          allowfullscreen
        ></iframe>
        <button
          :if={!@playing?}
          type="button"
          phx-click="play"
          phx-value-id={@step_id}
          class="group absolute inset-0 size-full"
          aria-label={"Play #{@item.title}"}
        >
          <img
            :if={@item.thumbnail_url}
            src={@item.thumbnail_url}
            alt=""
            loading="lazy"
            class="size-full object-cover opacity-90 transition group-hover:opacity-100"
          />
          <span class="absolute inset-0 grid place-items-center">
            <span class="grid size-14 place-items-center rounded-full bg-red-600 text-white shadow-lg transition group-hover:scale-110">
              <.icon name="hero-play-solid" class="size-7" />
            </span>
          </span>
        </button>
      </div>
      <a
        :if={!Item.embedded?(@item)}
        href={@item.url}
        target="_blank"
        rel="noopener noreferrer"
        class="flex aspect-video flex-col items-center justify-center gap-2 rounded-lg border border-base-300 bg-base-100 p-4 text-center transition hover:border-primary"
      >
        <.icon
          name={if(@item.kind == :course, do: "hero-academic-cap", else: "hero-magnifying-glass")}
          class="size-10 opacity-70"
        />
        <span class="text-sm opacity-75">
          {if @item.kind == :course, do: "Open the course", else: "Open the search"}
          <.icon name="hero-arrow-top-right-on-square-micro" class="size-4" />
        </span>
      </a>
      <p class="mt-2 font-medium leading-snug">
        <a href={@item.url} target="_blank" rel="noopener noreferrer" class="link-hover">{@item.title}</a>
      </p>
      <p class="text-xs opacity-70">{kind_label(@item.kind)} · {@item.provider}</p>
      <p :if={@item.note} class="text-xs opacity-60">{@item.note}</p>
    </div>
    """
  end

  defp kind_label(:video), do: "Video"
  defp kind_label(:playlist), do: "Playlist"
  defp kind_label(:course), do: "Free course"
  defp kind_label(:search), do: "Search"

  attr :finishing, :map, required: true
  attr :step, :map, required: true

  defp finish_panel(assigns) do
    ~H"""
    <form
      id="finish-form"
      phx-submit="complete"
      phx-change="note"
      class="mt-3 space-y-2 rounded-box bg-base-200/60 p-3"
    >
      <input type="hidden" name="step_id" value={@step.id} />
      <label for="finish-note" class="text-sm font-medium">What did you build or practise?</label>
      <textarea
        id="finish-note"
        name="note"
        rows="3"
        class="textarea w-full"
        placeholder={"e.g. #{@step.project}"}
        phx-debounce="300"
      >{@finishing.note}</textarea>

      <div :if={@finishing.result} id="coach-result" class="space-y-1.5">
        <.source_badge result={@finishing.result} id="coach-source" />
        <p class={[
          "text-sm font-medium",
          if(@finishing.result.value.verdict == :ready, do: "text-success", else: "text-warning")
        ]}>
          {if @finishing.result.value.verdict == :ready, do: "Looks ready.", else: "Not quite yet."}
        </p>
        <p class="text-sm">{@finishing.result.value.feedback}</p>
        <p :if={@finishing.result.value.next_focus} class="text-sm opacity-75">
          Next focus: {@finishing.result.value.next_focus}
        </p>
      </div>

      <div class="flex flex-wrap gap-2">
        <button
          id="ask-coach"
          type="button"
          phx-click="coach"
          disabled={@finishing.coaching? or String.trim(@finishing.note) == ""}
          class="btn btn-sm"
        >
          <.spinner :if={@finishing.coaching?} />
          <.icon :if={!@finishing.coaching?} name="hero-chat-bubble-left-right" class="size-4" />
          Ask the AI coach
        </button>
        <button id="mark-done" type="submit" class="btn btn-primary btn-sm">Mark done</button>
        <button type="button" phx-click="cancel_finish" class="btn btn-ghost btn-sm">Cancel</button>
      </div>
      <p class="text-xs opacity-60">
        The coach only advises: you decide when a step is done.
      </p>
    </form>
    """

    # --- Events ---------------------------------------------------------------
  end

  defp path_source(%{generated_by: "offline", llm_notes: nil}), do: "Standard step content (offline)."
  defp path_source(%{generated_by: "offline", llm_notes: notes}), do: "Standard step content (offline): #{notes}"
  defp path_source(%{generated_by: provider}), do: "Step content written by #{provider}."

  @impl true
  def handle_event("build_path", _params, socket) do
    {:ok, _path} = Planner.build_path(socket.assigns.profile)
    {:noreply, socket |> load(socket.assigns.profile.id) |> start_enrich()}
  end

  def handle_event("enrich", _params, socket), do: {:noreply, start_enrich(socket)}

  def handle_event("apply_replan", _params, socket) do
    {:ok, path} = Planner.apply_replan(socket.assigns.profile)

    {:noreply,
     socket
     |> assign(:enrich_result, nil)
     |> put_flash(:info, "Path updated to version #{path.version}. Your completed steps were kept.")
     |> load(socket.assigns.profile.id)}
  end

  def handle_event("open_finish", %{"id" => id}, socket) do
    {:noreply, assign(socket, :finishing, %{step_id: String.to_integer(id), note: "", result: nil, coaching?: false})}
  end

  def handle_event("note", %{"note" => note}, socket) do
    {:noreply, update(socket, :finishing, &%{&1 | note: note})}
  end

  def handle_event("cancel_finish", _params, socket), do: {:noreply, assign(socket, :finishing, nil)}

  def handle_event("coach", _params, %{assigns: %{finishing: finishing}} = socket) do
    %{profile: profile, llm: %{preferred: prefer}} = socket.assigns
    step = Paths.get_step!(finishing.step_id)

    {:noreply,
     socket
     |> assign(:finishing, %{finishing | coaching?: true, result: nil})
     |> start_async(:coach, fn -> ProgressCoach.assess(profile, step, finishing.note, prefer: prefer) end)}
  end

  def handle_event("complete", %{"step_id" => id} = params, socket) do
    step = Paths.get_step!(id)

    # --- Async ----------------------------------------------------------------
    case Progress.complete_step(step, params["note"]) do
      {:ok, %{next: next}} ->
        message =
          if next,
            do: "Nice work on #{Skills.name(step.skill_id)}! Your level was updated. Next up: #{next.title}.",
            else: "Nice work! That was the last step of your path."

        {:noreply, socket |> assign(:finishing, nil) |> put_flash(:info, message) |> load(socket.assigns.profile.id)}

      {:error, :already_done} ->
        {:noreply, socket |> assign(:finishing, nil) |> load(socket.assigns.profile.id)}
    end
  end

  def handle_event("find_courses", %{"id" => id}, socket) do
    case find_step(socket, id) do
      nil -> {:noreply, socket}
      step -> {:noreply, start_find(socket, step)}
    end
  end

  def handle_event("slide", %{"id" => id, "to" => to}, socket) do
    with %{id: step_id} <- find_step(socket, id),
         {index, ""} <- Integer.parse(to) do
      {:noreply,
       socket
       |> update(:slides, &Map.put(&1, step_id, max(index, 0)))
       |> update(:playing, &if(&1 == step_id, do: nil, else: &1))}
    else
      _ -> {:noreply, socket}
    end
  end

  def handle_event("play", %{"id" => id}, socket) do
    case find_step(socket, id) do
      nil -> {:noreply, socket}
      step -> {:noreply, assign(socket, :playing, step.id)}
    end
  end

  def handle_event("skip", %{"id" => id}, socket) do
    {:ok, _} = id |> Paths.get_step!() |> Progress.skip_step()
    {:noreply, load(socket, socket.assigns.profile.id)}
  end

  def handle_event("reopen", %{"id" => id}, socket) do
    {:ok, _} = id |> Paths.get_step!() |> Progress.reopen_step()
    {:noreply, load(socket, socket.assigns.profile.id)}
  end

  defp start_enrich(socket) do
    %{profile: profile, path: path, llm: %{preferred: prefer}} = socket.assigns

    socket
    |> assign(enriching?: true, enrich_result: nil)
    |> start_async(:enrich, fn -> PathEnricher.enrich(profile, path, prefer: prefer) end)
  end

  @impl true
  def handle_async(:enrich, {:ok, %Result{} = result}, socket) do
    {:noreply, socket |> assign(enriching?: false, enrich_result: result) |> load(socket.assigns.profile.id)}
  end

  def handle_async(:enrich, {:exit, _reason}, socket) do
    {:noreply,
     socket
     |> assign(:enriching?, false)
     |> put_flash(:error, "Personalising the path failed unexpectedly; the standard content is still there.")}
  end

  def handle_async(:coach, {:ok, %Result{} = result}, socket) do
    {:noreply, update(socket, :finishing, &(&1 && %{&1 | coaching?: false, result: result}))}
  end

  def handle_async(:coach, {:exit, _reason}, socket) do
    {:noreply,
     socket
     |> update(:finishing, &(&1 && %{&1 | coaching?: false}))
     |> put_flash(:error, "The coach is unavailable right now. You can still mark the step done.")}
  end

  def handle_async({:courses, step_id}, result, socket) do
    socket = update(socket, :finding, &MapSet.delete(&1, step_id))

    case result do
      {:ok, {:ok, list}} ->
        {:noreply,
         socket
         |> update(:courses, &Map.put(&1, {list.skill_id, list.level}, list))
         |> update(:slides, &Map.put(&1, step_id, 0))
         |> update(:playing, &if(&1 == step_id, do: nil, else: &1))}

      _failed ->
        {:noreply, put_flash(socket, :error, "Couldn't look up courses right now. Try again in a moment.")}
    end
  end

  defp start_find(socket, step) do
    if MapSet.member?(socket.assigns.finding, step.id) do
      socket
    else
      prefer = socket.assigns.llm.preferred

      socket
      |> update(:finding, &MapSet.put(&1, step.id))
      |> start_async({:courses, step.id}, fn -> Courses.find(step, prefer: prefer) end)
    end
  end

  defp find_step(%{assigns: %{path: %{steps: steps}}}, id), do: Enum.find(steps, &(to_string(&1.id) == id))
  defp find_step(_socket, _id), do: nil
end
