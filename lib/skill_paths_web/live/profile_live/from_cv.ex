defmodule SkillPathsWeb.ProfileLive.FromCV do
  @moduledoc """
  Creates a profile from a CV (PDF or Word). The learner picks AI reading or
  the offline scan, reviews what was found (name, years, skills and levels),
  and only then is anything saved. The uploaded file is never stored.
  """
  use SkillPathsWeb, :live_view

  alias SkillPaths.Agent.CVReader
  alias SkillPaths.Agent.Result
  alias SkillPaths.CV
  alias SkillPaths.LLM
  alias SkillPaths.Profiles
  alias SkillPaths.Profiles.Profile
  alias SkillPaths.Skills

  @max_file_size 5_000_000

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: "New profile from a CV", ai?: LLM.available?())
     |> assign(mode: if(LLM.available?(), do: :ai, else: :offline))
     |> reset()
     |> allow_upload(:cv, accept: CV.extensions(), max_entries: 1, max_file_size: @max_file_size)}
  end

  defp reset(socket), do: assign(socket, step: :upload, reading?: false, result: nil, found: [], picks: %{}, form: nil)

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
        <h1 class="text-2xl font-semibold tracking-tight">New profile from a CV</h1>
        <p class="max-w-2xl opacity-75">
          Upload a CV as PDF or Word. SkillPaths reads the skills it lists, and you check them
          before the profile is created.
        </p>
      </section>

      <.upload_step
        :if={@step == :upload}
        uploads={@uploads}
        mode={@mode}
        ai?={@ai?}
        reading?={@reading?}
      />
      <.review_step
        :if={@step == :review}
        form={@form}
        found={@found}
        picks={@picks}
        result={@result}
        mode={@mode}
      />
    </Layouts.app>
    """
  end

  attr :uploads, :map, required: true
  attr :mode, :atom, required: true
  attr :ai?, :boolean, required: true
  attr :reading?, :boolean, required: true

  defp upload_step(assigns) do
    ~H"""
    <form
      id="cv-form"
      phx-change="cv_change"
      phx-submit="read"
      class="space-y-4 rounded-box border border-base-300 p-4"
    >
      <div
        class="rounded-box border-2 border-dashed border-base-300 p-6 text-center"
        phx-drop-target={@uploads.cv.ref}
      >
        <.icon name="hero-document-arrow-up" class="mx-auto size-8 opacity-60" />
        <p class="mt-2 text-sm opacity-75">Drop your CV here, or choose a file.</p>
        <.live_file_input upload={@uploads.cv} class="file-input file-input-sm mt-3 w-full max-w-xs" />
        <p class="mt-2 text-xs opacity-60">PDF, Word (.docx) or older Word (.doc), up to 5 MB.</p>
        <div :for={entry <- @uploads.cv.entries} class="mt-3 text-sm">
          <span class="font-medium">{entry.client_name}</span>
          <progress
            :if={entry.progress < 100}
            class="progress w-40 align-middle"
            value={entry.progress}
            max="100"
          />
          <p :for={error <- upload_errors(@uploads.cv, entry)} class="text-error">
            {upload_error(error)}
          </p>
        </div>
        <p :for={error <- upload_errors(@uploads.cv)} class="mt-2 text-sm text-error">
          {upload_error(error)}
        </p>
      </div>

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
              Understands the work you describe, not just skill names, and estimates levels
              from years and seniority. Email addresses and phone numbers are removed before
              the text goes to the AI provider shown in the header.
            </span>
            <span :if={!@ai?} class="block text-sm text-warning">
              No AI key is configured, so only the offline scan is available.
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
            <span class="font-medium">Offline scan</span>
            <span class="badge badge-warning badge-sm ml-1">less accurate</span>
            <span class="block text-sm opacity-75">
              Only finds skills the CV names (or a common alias, like "Postgres"), and guesses
              levels from nearby words such as "expert" or "5 years". Nothing leaves this server.
            </span>
          </span>
        </label>
      </fieldset>

      <p class="text-xs opacity-60">
        The file is read once and not stored. Only the skills you confirm are saved.
      </p>

      <button
        id="cv-read"
        type="submit"
        class="btn btn-primary w-full sm:w-auto"
        disabled={@reading? or @uploads.cv.entries == []}
      >
        <.spinner :if={@reading?} />
        <.icon :if={!@reading?} name="hero-document-magnifying-glass" class="size-4" />
        {if @reading?, do: "Reading your CV…", else: "Read CV"}
      </button>
    </form>
    """
  end

  attr :form, :any, required: true
  attr :found, :list, required: true
  attr :picks, :map, required: true
  attr :result, Result, required: true
  attr :mode, :atom, required: true

  defp review_step(assigns) do
    ~H"""
    <.form
      for={@form}
      id="cv-profile-form"
      phx-change="review_change"
      phx-submit="create"
      class="space-y-4"
    >
      <p
        :if={@mode == :offline}
        id="cv-source"
        class="flex items-start gap-1.5 rounded-lg bg-warning/15 px-2.5 py-1.5 text-xs"
      >
        <.icon name="hero-signal-slash-micro" class="mt-px size-4 shrink-0" />
        <span>
          Offline scan: it only finds skills the CV names, and the levels are rough guesses.
          AI reading is more accurate. Check the list before you create the profile.
        </span>
      </p>
      <div :if={@mode == :ai} class="space-y-1">
        <.source_badge result={@result} id="cv-source" />
        <p :if={@result.source == :offline} class="text-xs opacity-75">
          The skills below come from the offline scan, which is less accurate: check them closely.
        </p>
      </div>

      <section class="grid gap-x-4 rounded-box border border-base-300 p-4 sm:grid-cols-2">
        <.input field={@form[:name]} label="Name" required />
        <.input field={@form[:years_experience]} type="number" label="Years of experience" min="0" />
        <.input
          field={@form[:goal_type]}
          type="select"
          label="Goal type"
          options={[{"A role", :role}, {"A project", :project}, {"A new stack", :stack}]}
        />
        <.input
          field={@form[:goal_text]}
          label="Goal (optional, you can set it later)"
          placeholder="e.g. Become a DevOps engineer"
        />
      </section>

      <section class="rounded-box border border-base-300 p-4">
        <h2 class="font-semibold">Skills found ({map_size(@picks)})</h2>
        <p class="mb-3 text-sm opacity-75">
          Untick anything that's wrong and adjust levels. You can add more skills after creating
          the profile.
        </p>
        <p :if={@found == []} id="cv-no-skills" class="text-sm opacity-75">
          No skills from the skill list were found in this CV. You can still create the profile
          and add skills by hand.
        </p>
        <ul id="cv-skills" class="divide-y divide-base-300">
          <li
            :for={found <- @found}
            id={"cv-skill-#{found.skill_id}"}
            class="flex flex-wrap items-center gap-x-3 gap-y-1 py-2"
          >
            <input type="hidden" name={"skills[#{found.skill_id}][include]"} value="false" />
            <input
              type="checkbox"
              id={"cv-skill-#{found.skill_id}-include"}
              name={"skills[#{found.skill_id}][include]"}
              value="true"
              checked={@picks[found.skill_id].include}
              class="checkbox checkbox-sm"
            />
            <label for={"cv-skill-#{found.skill_id}-include"} class="min-w-32 flex-1 font-medium">
              {Skills.name(found.skill_id)}
            </label>
            <select
              name={"skills[#{found.skill_id}][level]"}
              class="select select-sm w-40"
              aria-label={"Level for #{Skills.name(found.skill_id)}"}
            >
              {Phoenix.HTML.Form.options_for_select(level_options(), @picks[found.skill_id].level)}
            </select>
            <p :if={found.evidence != ""} class="basis-full text-xs opacity-60">“{found.evidence}”</p>
          </li>
        </ul>
      </section>

      <div class="flex flex-wrap gap-2">
        <.button variant="primary" phx-disable-with="Creating…">Create profile</.button>
        <button type="button" class="btn btn-ghost" phx-click="start_over">Use another CV</button>
      </div>
    </.form>
    """
  end

  defp upload_error(:too_large), do: "The file is larger than 5 MB."
  defp upload_error(:not_accepted), do: "Only PDF and Word files (.pdf, .docx, .doc) are accepted."
  defp upload_error(:too_many_files), do: "Upload one CV at a time."
  defp upload_error(_error), do: "The upload failed. Try again."

  @impl true
  def handle_event("cv_change", params, socket), do: {:noreply, assign(socket, :mode, mode(params, socket))}

  def handle_event("read", params, socket) do
    mode = mode(params, socket)
    socket = assign(socket, :mode, mode)

    case consume_uploaded_entries(socket, :cv, fn %{path: path}, _entry -> {:ok, CV.extract_text(path)} end) do
      [] -> {:noreply, put_flash(socket, :error, "Choose a CV file first.")}
      [{:error, reason}] -> {:noreply, put_flash(socket, :error, CV.describe_error(reason))}
      [{:ok, text}] -> {:noreply, read(socket, mode, text)}
    end
  end

  def handle_event("review_change", params, socket) do
    {:noreply,
     socket
     |> update_picks(params["skills"])
     |> assign(:form, to_form(Profiles.change_profile(%Profile{}, params["profile"] || %{}), action: :validate))}
  end

  def handle_event("create", params, socket) do
    socket = update_picks(socket, params["skills"])

    skills =
      for %{skill_id: id} <- socket.assigns.found,
          %{include: true, level: level} <- [socket.assigns.picks[id]] do
        %{skill_id: id, level: level}
      end

    case Profiles.create_profile_with_skills(params["profile"] || %{}, skills) do
      {:ok, profile} ->
        {:noreply,
         socket
         |> put_flash(:info, "Profile created with #{length(skills)} skills from your CV. Check them, then set a goal.")
         |> push_navigate(to: ~p"/profiles/#{profile}")}

      {:error, changeset} ->
        {:noreply, assign(socket, :form, to_form(changeset))}
    end
  end

  def handle_event("start_over", _params, socket), do: {:noreply, reset(socket)}

  # The radio is disabled without a key, but never trust the client on it.
  defp mode(%{"mode" => "ai"}, %{assigns: %{ai?: true}}), do: :ai
  defp mode(%{"mode" => _}, _socket), do: :offline
  defp mode(_params, socket), do: socket.assigns.mode

  defp read(socket, :offline, text), do: review(socket, %Result{value: CV.scan(text), source: :offline})

  defp read(socket, :ai, text) do
    prefer = socket.assigns.llm.preferred

    socket
    |> assign(:reading?, true)
    |> start_async(:read_cv, fn -> CVReader.read(text, prefer: prefer) end)
  end

  @impl true
  def handle_async(:read_cv, {:ok, %Result{} = result}, socket), do: {:noreply, review(socket, result)}

  def handle_async(:read_cv, {:exit, _reason}, socket) do
    {:noreply,
     socket
     |> assign(:reading?, false)
     |> put_flash(:error, "Reading the CV failed unexpectedly. Try again, or use the offline scan.")}
  end

  defp review(socket, %Result{value: value} = result) do
    attrs = %{"name" => value.name, "years_experience" => value.years_experience}

    assign(socket,
      step: :review,
      reading?: false,
      result: result,
      found: value.skills,
      picks: Map.new(value.skills, &{&1.skill_id, %{include: true, level: &1.level}}),
      form: to_form(Profiles.change_profile(%Profile{}, attrs))
    )
  end

  # Only skills that were found can be picked; levels are clamped to the scale.
  defp update_picks(socket, params) when is_map(params) do
    picks =
      Map.new(socket.assigns.picks, fn {id, pick} ->
        case params[to_string(id)] do
          %{} = row -> {id, %{include: row["include"] == "true", level: parse_level(row["level"], pick.level)}}
          nil -> {id, pick}
        end
      end)

    assign(socket, :picks, picks)
  end

  defp update_picks(socket, _params), do: socket

  defp parse_level(value, default) do
    case Integer.parse(to_string(value)) do
      {level, ""} -> level |> max(Enum.min(Skills.levels())) |> min(Enum.max(Skills.levels()))
      _ -> default
    end
  end
end
