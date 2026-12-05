defmodule SkillPathsWeb.ProfileLive.Review do
  @moduledoc """
  The review step shared by the "start from…" pages (CV, GitHub): what was
  found is shown as a form (name, years, goal, GitHub link, and each skill
  with a tick box and level), and only what the learner confirms is saved.

  A LiveView calls `assign_review/3` with the reading's result, forwards its
  change and submit events to `change/2` and `create/2`, and renders
  `review_step/1`.
  """
  use SkillPathsWeb, :html

  alias Phoenix.LiveView.Socket
  alias SkillPaths.Agent.Result
  alias SkillPaths.Profiles
  alias SkillPaths.Profiles.Profile
  alias SkillPaths.Skills

  @doc "Puts a reading's result up for review: every found skill ticked, the form prefilled."
  @spec assign_review(Socket.t(), Result.t(), map()) :: Socket.t()
  def assign_review(socket, %Result{value: value} = result, attrs \\ %{}) do
    attrs = Map.merge(%{"name" => value.name, "years_experience" => value.years_experience || 0}, attrs)

    assign(socket,
      step: :review,
      reading?: false,
      result: result,
      found: value.skills,
      picks: Map.new(value.skills, &{&1.skill_id, %{include: true, level: &1.level}}),
      form: to_form(Profiles.change_profile(%Profile{}, attrs))
    )
  end

  @doc "Blank review assigns, for a page's first step."
  @spec reset(Socket.t()) :: Socket.t()
  def reset(socket), do: assign(socket, step: :upload, reading?: false, result: nil, found: [], picks: %{}, form: nil)

  @doc "Applies a change event: ticks, levels and live form validation."
  @spec change(Socket.t(), map()) :: Socket.t()
  def change(socket, params) do
    socket
    |> update_picks(params["skills"])
    |> assign(:form, to_form(Profiles.change_profile(%Profile{}, params["profile"] || %{}), action: :validate))
  end

  @doc """
  Creates the profile with the ticked skills. `{:ok, profile, skill_count}`,
  or `{:error, socket}` with the form's errors.
  """
  @spec create(Socket.t(), map()) ::
          {:ok, Profile.t(), non_neg_integer()} | {:error, Socket.t()}
  def create(socket, params) do
    socket = update_picks(socket, params["skills"])

    skills =
      for %{skill_id: id} <- socket.assigns.found,
          %{include: true, level: level} <- [socket.assigns.picks[id]] do
        %{skill_id: id, level: level}
      end

    case Profiles.create_profile_with_skills(params["profile"] || %{}, skills) do
      {:ok, profile} -> {:ok, profile, length(skills)}
      {:error, changeset} -> {:error, assign(socket, :form, to_form(changeset))}
    end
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

  attr :id, :string, required: true, doc: "prefix for element ids, e.g. \"cv\""
  attr :form, :any, required: true
  attr :found, :list, required: true
  attr :picks, :map, required: true
  attr :result, Result, required: true
  attr :mode, :atom, required: true, doc: ":ai or :offline, as the learner chose"
  attr :offline_note, :string, required: true, doc: "shown when read without AI"
  attr :fallback_note, :string, required: true, doc: "shown when AI was chosen but the offline reading answered"
  attr :empty_note, :string, required: true
  attr :again_label, :string, required: true
  attr :quote_evidence, :boolean, default: true, doc: "evidence is quoted text (a CV), not a description"

  @doc "The review form."
  def review_step(assigns) do
    ~H"""
    <.form
      for={@form}
      id={"#{@id}-profile-form"}
      phx-change="review_change"
      phx-submit="create"
      class="space-y-4"
    >
      <p
        :if={@mode == :offline}
        id={"#{@id}-source"}
        class="flex items-start gap-1.5 rounded-lg bg-warning/15 px-2.5 py-1.5 text-xs"
      >
        <.icon name="hero-signal-slash-micro" class="mt-px size-4 shrink-0" />
        <span>{@offline_note}</span>
      </p>
      <div :if={@mode == :ai} class="space-y-1">
        <.source_badge result={@result} id={"#{@id}-source"} />
        <p :if={@result.source == :offline} class="text-xs opacity-75">{@fallback_note}</p>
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
        <div class="sm:col-span-2">
          <.input
            field={@form[:github_url]}
            type="text"
            inputmode="url"
            label="GitHub profile (optional)"
            placeholder="https://github.com/your-username"
          />
        </div>
      </section>

      <section class="rounded-box border border-base-300 p-4">
        <h2 class="font-semibold">Skills found ({map_size(@picks)})</h2>
        <p class="mb-3 text-sm opacity-75">
          Untick anything that's wrong and adjust levels. You can add more skills after creating
          the profile.
        </p>
        <p :if={@found == []} id={"#{@id}-no-skills"} class="text-sm opacity-75">{@empty_note}</p>
        <ul id={"#{@id}-skills"} class="divide-y divide-base-300">
          <li
            :for={found <- @found}
            id={"#{@id}-skill-#{found.skill_id}"}
            class="flex flex-wrap items-center gap-x-3 gap-y-1 py-2"
          >
            <input type="hidden" name={"skills[#{found.skill_id}][include]"} value="false" />
            <input
              type="checkbox"
              id={"#{@id}-skill-#{found.skill_id}-include"}
              name={"skills[#{found.skill_id}][include]"}
              value="true"
              checked={@picks[found.skill_id].include}
              class="checkbox checkbox-sm"
            />
            <label for={"#{@id}-skill-#{found.skill_id}-include"} class="min-w-32 flex-1 font-medium">
              {Skills.name(found.skill_id)}
            </label>
            <select
              name={"skills[#{found.skill_id}][level]"}
              class="select select-sm w-40"
              aria-label={"Level for #{Skills.name(found.skill_id)}"}
            >
              {Phoenix.HTML.Form.options_for_select(level_options(), @picks[found.skill_id].level)}
            </select>
            <p :if={found.evidence != ""} class="basis-full text-xs opacity-60">
              {if @quote_evidence, do: "“#{found.evidence}”", else: found.evidence}
            </p>
          </li>
        </ul>
      </section>

      <div class="flex flex-wrap gap-2">
        <.button variant="primary" phx-disable-with="Creating…">Create profile</.button>
        <button type="button" class="btn btn-ghost" phx-click="start_over">{@again_label}</button>
      </div>
    </.form>
    """
  end
end
