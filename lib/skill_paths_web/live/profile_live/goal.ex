defmodule SkillPathsWeb.ProfileLive.Goal do
  @moduledoc """
  Capability 2, gap analysis. The learner sets a goal, gets target skills
  (from the AI goal interpreter, a curated template, or by hand), adjusts
  them, and sees the resulting gap computed from the skill graph.
  """
  use SkillPathsWeb, :live_view

  alias SkillPaths.Agent.GoalInterpreter
  alias SkillPaths.Agent.Result
  alias SkillPaths.Gaps
  alias SkillPaths.Goals
  alias SkillPaths.Goals.Templates
  alias SkillPaths.Paths
  alias SkillPaths.Planner
  alias SkillPaths.Profiles
  alias SkillPaths.Skills

  on_mount {SkillPathsWeb.ProfileAccess, :require_unlocked}

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    {:ok,
     socket
     |> assign(suggestion: nil, suggesting?: false, add_form: blank_add_form())
     |> load(id)}
  end

  defp load(socket, id) do
    profile = Profiles.get_profile!(id)
    targets = Goals.list_targets(profile)
    levels = Profiles.skill_levels(profile)
    gaps = Gaps.compute(levels, targets)

    assign(socket,
      profile: profile,
      page_title: "#{profile.name} · Goal",
      goal_form: to_form(Profiles.change_profile(profile)),
      targets: targets,
      levels: levels,
      gaps: gaps,
      met: Gaps.met(levels, targets),
      hours: gaps |> Paths.draft_steps() |> Enum.sum_by(& &1.est_hours),
      has_path?: Paths.count_versions(profile.id) > 0
    )
  end

  defp blank_add_form, do: to_form(%{"name" => "", "level" => "3"}, as: :target)

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} llm={@llm}>
      <.profile_header profile={@profile} active={:goal} />

      <div class="grid gap-6 lg:grid-cols-2">
        <section class="space-y-4">
          <.form
            for={@goal_form}
            id="goal-form"
            phx-submit="save_goal"
            class="rounded-box border border-base-300 p-4"
          >
            <h2 class="mb-2 font-semibold">Your goal</h2>
            <.input
              field={@goal_form[:goal_type]}
              type="select"
              label="Goal type"
              options={[{"A role", :role}, {"A project", :project}, {"A new stack", :stack}]}
            />
            <.input
              field={@goal_form[:goal_text]}
              type="textarea"
              label="Describe it in your own words"
            />
            <.button class="btn-sm">Save goal</.button>
          </.form>

          <div class="rounded-box border border-base-300 p-4">
            <h2 class="font-semibold">What does this goal need?</h2>
            <p class="mb-3 text-sm opacity-70">
              Let the AI mentor map your goal onto the skill graph, or start from a curated template.
            </p>
            <div class="flex flex-wrap items-center gap-2">
              <button
                id="suggest-button"
                type="button"
                phx-click="suggest"
                disabled={@suggesting? or is_nil(@profile.goal_text)}
                class="btn btn-primary btn-sm"
              >
                <.spinner :if={@suggesting?} />
                <.icon :if={!@suggesting?} name="hero-sparkles" class="size-4" />
                {if @suggesting?, do: "Thinking…", else: "Suggest skills with AI"}
              </button>
              <form id="template-form" phx-change="use_template">
                <select name="template" class="select select-sm" aria-label="Use a template">
                  <option value="">…or use a template</option>
                  <option :for={template <- Templates.all()} value={template.key}>
                    {template.name}
                  </option>
                </select>
              </form>
            </div>

            <div
              :if={@suggestion}
              id="suggestion"
              class="mt-4 space-y-3 rounded-box bg-base-200/60 p-3"
            >
              <.source_badge result={@suggestion} id="suggestion-source" />
              <p :if={@suggestion.value.summary} class="text-sm">{@suggestion.value.summary}</p>
              <p :if={@suggestion.value.suggestions == []} class="text-sm">
                No skills matched this goal offline. Try a template or add targets by hand.
              </p>
              <ul class="space-y-1.5">
                <li :for={s <- @suggestion.value.suggestions} class="flex items-start gap-2 text-sm">
                  <.level_badge level={s.target_level} />
                  <span>
                    <span class="font-medium">{Skills.name(s.skill_id)}</span>
                    <span :if={s[:reason]} class="opacity-70"> · {s.reason}</span>
                  </span>
                </li>
              </ul>
              <div :if={@suggestion.value.suggestions != []} class="flex gap-2">
                <button
                  id="apply-suggestion"
                  type="button"
                  phx-click="apply_suggestion"
                  class="btn btn-primary btn-sm"
                >
                  Use these as targets
                </button>
                <button type="button" phx-click="dismiss_suggestion" class="btn btn-ghost btn-sm">Dismiss</button>
              </div>
            </div>
          </div>

          <div class="rounded-box border border-base-300 p-4">
            <h2 class="mb-2 font-semibold">Target skills</h2>
            <p :if={@targets == []} id="targets-empty" class="text-sm opacity-70">No targets yet.</p>
            <ul id="targets" class="divide-y divide-base-300">
              <li
                :for={t <- @targets}
                id={"target-#{t.skill_id}"}
                class={["flex flex-wrap items-center gap-2 py-2", t.excluded && "opacity-50"]}
              >
                <span class={["min-w-28 flex-1 font-medium", t.excluded && "line-through"]}>
                  {Skills.name(t.skill_id)}
                  <span class="badge badge-ghost badge-xs ml-1">{source_label(t.source)}</span>
                </span>
                <form id={"target-level-#{t.skill_id}"} phx-change="set_target_level">
                  <input type="hidden" name="skill_id" value={t.skill_id} />
                  <select
                    name="level"
                    class="select select-xs w-36"
                    aria-label="Target level"
                    disabled={t.excluded}
                  >
                    {Phoenix.HTML.Form.options_for_select(level_options(), t.target_level)}
                  </select>
                </form>
                <button
                  type="button"
                  phx-click="toggle_target"
                  phx-value-skill_id={t.skill_id}
                  class="btn btn-ghost btn-xs"
                >
                  {if t.excluded, do: "Include", else: "Exclude"}
                </button>
                <p :if={t.reason} class="w-full text-xs opacity-60">{t.reason}</p>
              </li>
            </ul>
            <.form
              for={@add_form}
              id="add-target-form"
              phx-submit="add_target"
              class="mt-3 flex flex-wrap items-end gap-2"
            >
              <div class="min-w-40 flex-1">
                <.input
                  field={@add_form[:name]}
                  label="Add a skill"
                  list="skill-names"
                  autocomplete="off"
                />
              </div>
              <div class="w-40">
                <.input
                  field={@add_form[:level]}
                  type="select"
                  label="Needed level"
                  options={level_options()}
                />
              </div>
              <.button class="btn-sm mb-2">Add</.button>
              <.skill_datalist />
            </.form>
          </div>
        </section>

        <section class="space-y-4">
          <div class="rounded-box border border-base-300 p-4">
            <div class="flex items-baseline justify-between">
              <h2 class="font-semibold">Skill gap</h2>
              <span :if={@gaps != []} class="text-sm opacity-70">
                {length(@gaps)} skills · about {@hours} hours
              </span>
            </div>
            <p :if={@gaps == [] and @targets != []} id="no-gap" class="mt-2 text-sm">
              <.icon name="hero-check-badge" class="size-5 text-success" />
              You already meet every target.
            </p>
            <ol id="gaps" class="mt-3 space-y-2">
              <li
                :for={gap <- @gaps}
                id={"gap-#{gap.skill_id}"}
                class="rounded-lg border border-base-300 p-2.5"
              >
                <div class="flex items-center gap-2">
                  <span class="font-medium">{Skills.name(gap.skill_id)}</span>
                  <span class="ml-auto text-sm">
                    {Skills.level_name(gap.current)} →
                    <span class="font-medium">{Skills.level_name(gap.required)}</span>
                  </span>
                </div>
                <p class="mt-0.5 text-xs opacity-70">{gap_reason(gap)}</p>
              </li>
            </ol>
            <div :if={@met != []} class="mt-4">
              <h3 class="text-sm font-semibold">Already there</h3>
              <p class="text-sm opacity-70">{Enum.map_join(@met, ", ", &Skills.name(&1.skill_id))}</p>
            </div>
          </div>

          <button
            :if={!@has_path? and @gaps != []}
            id="build-path"
            type="button"
            phx-click="build_path"
            class="btn btn-primary w-full"
          >
            Build my learning path <.icon name="hero-arrow-right-micro" class="size-4" />
          </button>
          <.link
            :if={@has_path?}
            navigate={~p"/profiles/#{@profile}/path"}
            id="to-path"
            class="btn btn-primary w-full"
          >
            Go to learning path <.icon name="hero-arrow-right-micro" class="size-4" />
          </.link>
        </section>
      </div>
    </Layouts.app>
    """

    # --- Events ---------------------------------------------------------------
  end

  defp source_label(:llm), do: "AI"
  defp source_label(:template), do: "template"
  defp source_label(:manual), do: "you"

  defp gap_reason(%{reason: :goal, note: nil}), do: "Needed for your goal"
  defp gap_reason(%{reason: :goal, note: note}), do: note

  defp gap_reason(%{reason: {:foundation_for, ids}}), do: "Foundation for #{Enum.map_join(ids, ", ", &Skills.name/1)}"

  @impl true
  def handle_event("save_goal", %{"profile" => params}, socket) do
    case Profiles.update_profile(socket.assigns.profile, params) do
      {:ok, _} -> {:noreply, socket |> put_flash(:info, "Goal saved.") |> load(socket.assigns.profile.id)}
      {:error, changeset} -> {:noreply, assign(socket, :goal_form, to_form(changeset))}
    end
  end

  def handle_event("suggest", _params, socket) do
    profile = socket.assigns.profile
    prefer = socket.assigns.llm.preferred

    {:noreply,
     socket
     |> assign(suggesting?: true, suggestion: nil)
     |> start_async(:suggest, fn -> GoalInterpreter.suggest(profile, prefer: prefer) end)}
  end

  def handle_event("use_template", %{"template" => ""}, socket), do: {:noreply, socket}

  def handle_event("use_template", %{"template" => key}, socket) do
    case Templates.get(key) do
      nil ->
        {:noreply, socket}

      template ->
        suggestions = Enum.map(template.skills, &Map.put(&1, :reason, "Part of the #{template.name} template"))
        value = %{summary: "Curated template: #{template.name}.", suggestions: suggestions, template: template}
        {:noreply, assign(socket, :suggestion, %Result{value: value, source: :offline, attempts: []})}
    end
  end

  def handle_event("apply_suggestion", _params, %{assigns: %{suggestion: %Result{} = result}} = socket) do
    source = if result.source == :llm, do: :llm, else: :template

    case Goals.apply_suggestions(socket.assigns.profile, result.value.suggestions, source) do
      {:ok, _targets} ->
        {:noreply,
         socket
         |> assign(:suggestion, nil)
         |> put_flash(:info, "Targets updated. Your own and excluded targets were kept.")
         |> load(socket.assigns.profile.id)}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "Couldn't save the targets. Please try again.")}
    end
  end

  def handle_event("dismiss_suggestion", _params, socket), do: {:noreply, assign(socket, :suggestion, nil)}

  # --- Async ----------------------------------------------------------------

  def handle_event("set_target_level", %{"skill_id" => skill_id, "level" => level}, socket) do
    {:ok, _} = Goals.put_manual_target(socket.assigns.profile, String.to_integer(skill_id), String.to_integer(level))
    {:noreply, load(socket, socket.assigns.profile.id)}
  end

  def handle_event("toggle_target", %{"skill_id" => skill_id}, socket) do
    skill_id = String.to_integer(skill_id)
    target = Enum.find(socket.assigns.targets, &(&1.skill_id == skill_id))
    :ok = Goals.set_excluded(socket.assigns.profile, skill_id, not target.excluded)
    {:noreply, load(socket, socket.assigns.profile.id)}
  end

  def handle_event("add_target", %{"target" => %{"name" => name, "level" => level}}, socket) do
    case Skills.find_by_name(name) do
      nil ->
        {:noreply, put_flash(socket, :error, "\"#{name}\" isn't in the skill graph. Pick one from the suggestions.")}

      skill ->
        {:ok, _} = Goals.put_manual_target(socket.assigns.profile, skill.id, String.to_integer(level))
        {:noreply, socket |> assign(:add_form, blank_add_form()) |> load(socket.assigns.profile.id)}
    end
  end

  def handle_event("build_path", _params, socket) do
    {:ok, _path} = Planner.build_path(socket.assigns.profile)
    {:noreply, push_navigate(socket, to: ~p"/profiles/#{socket.assigns.profile}/path?enrich=1")}
  end

  @impl true
  def handle_async(:suggest, {:ok, %Result{} = result}, socket) do
    {:noreply, assign(socket, suggesting?: false, suggestion: result)}
  end

  def handle_async(:suggest, {:exit, _reason}, socket) do
    {:noreply,
     socket
     |> assign(:suggesting?, false)
     |> put_flash(:error, "The suggestion failed unexpectedly. Try again, or use a template.")}
  end
end
