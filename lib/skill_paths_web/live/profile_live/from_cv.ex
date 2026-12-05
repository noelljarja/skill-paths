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
  alias SkillPathsWeb.ProfileLive.Review

  @max_file_size 5_000_000

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(page_title: "New profile from a CV", ai?: LLM.available?())
     |> assign(mode: if(LLM.available?(), do: :ai, else: :offline))
     |> Review.reset()
     |> allow_upload(:cv, accept: CV.extensions(), max_entries: 1, max_file_size: @max_file_size)}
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
      <Review.review_step
        :if={@step == :review}
        id="cv"
        form={@form}
        found={@found}
        picks={@picks}
        result={@result}
        mode={@mode}
        offline_note="Offline scan: it only finds skills the CV names, and the levels are rough guesses. AI reading is more accurate. Check the list before you create the profile."
        fallback_note="The skills below come from the offline scan, which is less accurate: check them closely."
        empty_note="No skills from the skill list were found in this CV. You can still create the profile and add skills by hand."
        again_label="Use another CV"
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

  def handle_event("review_change", params, socket), do: {:noreply, Review.change(socket, params)}

  def handle_event("create", params, socket) do
    case Review.create(socket, params) do
      {:ok, profile, count} ->
        {:noreply,
         socket
         |> put_flash(:info, "Profile created with #{count} skills from your CV. Check them, then set a goal.")
         |> push_navigate(to: ~p"/profiles/#{profile}")}

      {:error, socket} ->
        {:noreply, socket}
    end
  end

  def handle_event("start_over", _params, socket), do: {:noreply, Review.reset(socket)}

  # The radio is disabled without a key, but never trust the client on it.
  defp mode(%{"mode" => "ai"}, %{assigns: %{ai?: true}}), do: :ai
  defp mode(%{"mode" => _}, _socket), do: :offline
  defp mode(_params, socket), do: socket.assigns.mode

  defp read(socket, :offline, text), do: Review.assign_review(socket, %Result{value: CV.scan(text), source: :offline})

  defp read(socket, :ai, text) do
    prefer = socket.assigns.llm.preferred

    socket
    |> assign(:reading?, true)
    |> start_async(:read_cv, fn -> CVReader.read(text, prefer: prefer) end)
  end

  @impl true
  def handle_async(:read_cv, {:ok, %Result{} = result}, socket), do: {:noreply, Review.assign_review(socket, result)}

  def handle_async(:read_cv, {:exit, _reason}, socket) do
    {:noreply,
     socket
     |> assign(:reading?, false)
     |> put_flash(:error, "Reading the CV failed unexpectedly. Try again, or use the offline scan.")}
  end
end
