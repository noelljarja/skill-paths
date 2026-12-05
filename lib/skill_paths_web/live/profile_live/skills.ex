defmodule SkillPathsWeb.ProfileLive.Skills do
  @moduledoc """
  Capability 1, skill profile: the learner's skills with levels and years,
  plus their overall experience.
  """
  use SkillPathsWeb, :live_view

  alias SkillPaths.Planner
  alias SkillPaths.Profiles
  alias SkillPaths.Skills

  on_mount {SkillPathsWeb.ProfileAccess, :require_unlocked}

  @impl true
  def mount(%{"id" => id}, _session, socket) do
    {:ok, socket |> assign(:add_form, blank_add_form()) |> load(id)}
  end

  defp load(socket, id) do
    profile = Profiles.get_profile!(id)

    assign(socket,
      profile: profile,
      page_title: profile.name,
      profile_form: to_form(Profiles.change_profile(profile)),
      skills: Enum.sort_by(profile.skills, &{-&1.level, Skills.name(&1.skill_id)}),
      path_outdated?:
        Planner.changes?(Planner.preview_replan(profile)) and SkillPaths.Paths.count_versions(profile.id) > 0
    )
  end

  defp blank_add_form, do: to_form(%{"name" => "", "level" => "2", "years" => "0"}, as: :skill)

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} llm={@llm}>
      <.profile_header profile={@profile} active={:skills} />

      <div class="grid gap-6 md:grid-cols-[1fr_20rem]">
        <section class="space-y-4">
          <div
            :if={@path_outdated?}
            id="path-outdated"
            class="flex items-center gap-2 rounded-box bg-info/10 p-3 text-sm"
          >
            <.icon name="hero-information-circle" class="size-5" />
            Your skills changed since the path was planned.
            <.link navigate={~p"/profiles/#{@profile}/path"} class="link font-medium">
              Review the path changes
            </.link>
          </div>

          <h2 class="font-semibold">Skills you already have</h2>
          <p
            :if={@skills == []}
            id="skills-empty"
            class="rounded-box border border-dashed border-base-300 p-6 text-center opacity-70"
          >
            No skills yet. Add what you know, even at beginner level: it shortens your path.
          </p>
          <ul id="profile-skills" class="divide-y divide-base-300 rounded-box border border-base-300">
            <li
              :for={skill <- @skills}
              id={"skill-#{skill.skill_id}"}
              class="flex flex-wrap items-center gap-3 p-3"
            >
              <span class="min-w-32 flex-1 font-medium">{Skills.name(skill.skill_id)}</span>
              <form
                id={"skill-level-#{skill.skill_id}"}
                phx-change="update_skill"
                class="flex items-center gap-2"
              >
                <input type="hidden" name="skill_id" value={skill.skill_id} />
                <select name="level" class="select select-sm w-44" aria-label="Level">
                  {Phoenix.HTML.Form.options_for_select(level_options(), skill.level)}
                </select>
                <input
                  type="number"
                  name="years"
                  min="0"
                  max="60"
                  value={skill.years}
                  class="input input-sm w-20"
                  aria-label="Years"
                  phx-debounce="400"
                />
                <span class="text-xs opacity-60">yrs</span>
              </form>
              <button
                type="button"
                phx-click="remove_skill"
                phx-value-skill_id={skill.skill_id}
                class="btn btn-ghost btn-sm"
                aria-label={"Remove #{Skills.name(skill.skill_id)}"}
              >
                <.icon name="hero-x-mark" class="size-4" />
              </button>
            </li>
          </ul>

          <.form
            for={@add_form}
            id="add-skill-form"
            phx-submit="add_skill"
            class="rounded-box border border-base-300 bg-base-200/40 p-3"
          >
            <h3 class="mb-2 text-sm font-semibold">Add a skill</h3>
            <div class="flex flex-wrap items-end gap-2">
              <div class="min-w-48 flex-1">
                <.input
                  field={@add_form[:name]}
                  label="Skill"
                  list="skill-names"
                  placeholder="Start typing, e.g. Python"
                  autocomplete="off"
                />
              </div>
              <div class="w-44">
                <.input
                  field={@add_form[:level]}
                  type="select"
                  label="Level"
                  options={level_options()}
                />
              </div>
              <div class="w-24">
                <.input field={@add_form[:years]} type="number" label="Years" min="0" max="60" />
              </div>
              <.button variant="primary" class="mb-2">Add</.button>
            </div>
            <.skill_datalist />
          </.form>
        </section>

        <aside class="space-y-4">
          <.form
            for={@profile_form}
            id="experience-form"
            phx-change="validate_profile"
            phx-submit="save_profile"
            class="rounded-box border border-base-300 p-3"
          >
            <h3 class="mb-2 text-sm font-semibold">About you</h3>
            <.input field={@profile_form[:name]} label="Name" />
            <.input
              field={@profile_form[:years_experience]}
              type="number"
              label="Years of experience"
              min="0"
            />
            <.input
              field={@profile_form[:github_url]}
              type="text"
              inputmode="url"
              label="GitHub profile"
              placeholder="https://github.com/your-username"
            />
            <.button class="btn-sm w-full">Save</.button>
          </.form>
          <.pin_settings profile={@profile} />
          <div class="rounded-box bg-base-200/60 p-3 text-sm">
            <p class="font-medium">Levels</p>
            <ul class="mt-1 space-y-0.5 opacity-75">
              <li :for={{label, _} <- level_options()}>{label}</li>
            </ul>
          </div>
          <.link
            navigate={~p"/profiles/#{@profile}/goal"}
            class="btn btn-primary w-full"
            id="next-goal"
          >
            Next: goal & gap <.icon name="hero-arrow-right-micro" class="size-4" />
          </.link>
        </aside>
      </div>
    </Layouts.app>
    """
  end

  attr :profile, :any, required: true

  # PIN forms post to ProfilePinController, which writes the session.
  defp pin_settings(assigns) do
    ~H"""
    <section id="pin-settings" class="space-y-2 rounded-box border border-base-300 p-3 text-sm">
      <h3 class="flex items-center gap-1 font-semibold">
        <.icon name="hero-lock-closed-micro" class="size-4" /> Privacy
      </h3>

      <div :if={!Profiles.pin?(@profile)} class="space-y-2">
        <p class="text-xs opacity-75">
          Set a PIN so nobody else using this app can open, change or delete this profile.
        </p>
        <.form
          for={%{}}
          id="pin-set-form"
          action={~p"/profiles/#{@profile}/pin"}
          method="post"
          class="space-y-2"
        >
          <.pin_input name="pin" label="New PIN (4 to 8 digits)" />
          <.pin_input name="pin_confirmation" label="Repeat the PIN" />
          <button type="submit" class="btn btn-sm w-full">Set PIN</button>
        </.form>
      </div>

      <div :if={Profiles.pin?(@profile)} class="space-y-2">
        <p id="pin-status" class="text-xs opacity-75">
          Protected with a PIN. It's unlocked in this browser; everyone else needs the PIN.
        </p>
        <details class="rounded-lg border border-base-300 px-2 py-1">
          <summary class="cursor-pointer text-xs font-medium">Change PIN</summary>
          <.form
            for={%{}}
            id="pin-change-form"
            action={~p"/profiles/#{@profile}/pin"}
            method="post"
            class="space-y-2 py-2"
          >
            <.pin_input name="current_pin" label="Current PIN" />
            <.pin_input name="pin" label="New PIN" />
            <.pin_input name="pin_confirmation" label="Repeat the new PIN" />
            <button type="submit" class="btn btn-sm w-full">Change PIN</button>
          </.form>
        </details>
        <details class="rounded-lg border border-base-300 px-2 py-1">
          <summary class="cursor-pointer text-xs font-medium">Remove PIN</summary>
          <.form
            for={%{}}
            id="pin-remove-form"
            action={~p"/profiles/#{@profile}/pin"}
            method="delete"
            class="space-y-2 py-2"
          >
            <.pin_input name="current_pin" label="Current PIN" />
            <button type="submit" class="btn btn-sm btn-ghost w-full">Remove PIN</button>
          </.form>
        </details>
      </div>
    </section>
    """
  end

  attr :name, :string, required: true
  attr :label, :string, required: true

  defp pin_input(assigns) do
    ~H"""
    <label class="block">
      <span class="text-xs opacity-75">{@label}</span>
      <input
        type="password"
        name={@name}
        inputmode="numeric"
        pattern="[0-9]{4,8}"
        minlength="4"
        maxlength="8"
        autocomplete="off"
        required
        class="input input-sm w-full"
      />
    </label>
    """
  end

  @impl true
  def handle_event("add_skill", %{"skill" => params}, socket) do
    with %Skills.Skill{id: skill_id} <- Skills.find_by_name(params["name"]),
         {:ok, _} <-
           Profiles.put_skill(socket.assigns.profile, %{
             skill_id: skill_id,
             level: params["level"],
             years: params["years"]
           }) do
      {:noreply, socket |> assign(:add_form, blank_add_form()) |> load(socket.assigns.profile.id)}
    else
      nil ->
        {:noreply,
         socket
         |> assign(:add_form, to_form(params, as: :skill))
         |> put_flash(:error, "\"#{params["name"]}\" isn't in the skill graph. Pick one from the suggestions.")}

      {:error, changeset} ->
        {:noreply, put_flash(socket, :error, "Couldn't save: #{error_text(changeset)}")}
    end
  end

  def handle_event("update_skill", %{"skill_id" => skill_id} = params, socket) do
    attrs = %{skill_id: String.to_integer(skill_id), level: params["level"], years: params["years"]}

    case Profiles.put_skill(socket.assigns.profile, attrs) do
      {:ok, _} -> {:noreply, load(socket, socket.assigns.profile.id)}
      {:error, changeset} -> {:noreply, put_flash(socket, :error, "Couldn't save: #{error_text(changeset)}")}
    end
  end

  def handle_event("remove_skill", %{"skill_id" => skill_id}, socket) do
    :ok = Profiles.remove_skill(socket.assigns.profile, String.to_integer(skill_id))
    {:noreply, load(socket, socket.assigns.profile.id)}
  end

  def handle_event("validate_profile", %{"profile" => params}, socket) do
    changeset = Profiles.change_profile(socket.assigns.profile, params)
    {:noreply, assign(socket, :profile_form, to_form(changeset, action: :validate))}
  end

  def handle_event("save_profile", %{"profile" => params}, socket) do
    case Profiles.update_profile(socket.assigns.profile, params) do
      {:ok, _} -> {:noreply, socket |> put_flash(:info, "Saved.") |> load(socket.assigns.profile.id)}
      {:error, changeset} -> {:noreply, assign(socket, :profile_form, to_form(changeset))}
    end
  end

  defp error_text(changeset) do
    changeset
    |> Ecto.Changeset.traverse_errors(fn {message, _opts} -> message end)
    |> Enum.map_join("; ", fn {field, messages} -> "#{field} #{Enum.join(messages, ", ")}" end)
  end
end
