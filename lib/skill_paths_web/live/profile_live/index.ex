defmodule SkillPathsWeb.ProfileLive.Index do
  @moduledoc "Lists learner profiles and creates new ones."
  use SkillPathsWeb, :live_view

  alias SkillPaths.Profiles
  alias SkillPaths.Profiles.Profile
  alias SkillPathsWeb.ProfileAccess

  @impl true
  def mount(_params, session, socket) do
    profiles = Profiles.list_profiles()

    {:ok,
     socket
     |> assign(page_title: "Profiles", profiles_empty?: profiles == [], unlocked: ProfileAccess.unlocked(session))
     |> assign_form(Profiles.change_profile(%Profile{}))
     |> stream(:profiles, profiles)}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash} llm={@llm}>
      <section class="space-y-2">
        <h1 class="text-3xl font-semibold tracking-tight">Build a learning path to your next goal</h1>
        <p class="max-w-2xl opacity-75">
          Describe what you know and where you want to go. SkillPaths finds the gap using the
          skill graph, plans the steps, and keeps the plan honest as you progress, with an AI
          mentor when one is available and a solid offline plan when it isn't.
        </p>
      </section>

      <div class="grid gap-6 md:grid-cols-[1fr_22rem]">
        <section>
          <h2 class="mb-3 text-sm font-semibold uppercase tracking-wide opacity-60">Profiles</h2>
          <p
            :if={@profiles_empty?}
            id="profiles-empty"
            class="rounded-box border border-dashed border-base-300 p-6 text-center opacity-70"
          >
            No profiles yet. Create one to get started.
          </p>
          <ul id="profiles" phx-update="stream" class="space-y-3">
            <li
              :for={{dom_id, profile} <- @streams.profiles}
              id={dom_id}
              class="group flex items-center gap-3 rounded-box border border-base-300 bg-base-100 p-4 transition hover:border-primary/60 hover:shadow-sm"
            >
              <.link
                :if={!ProfileAccess.open?(profile, @unlocked)}
                navigate={~p"/profiles/#{profile}/unlock"}
                class="min-w-0 flex-1"
              >
                <p class="font-medium">{profile.name}</p>
                <p class="flex items-center gap-1 text-sm opacity-70">
                  <.icon name="hero-lock-closed-micro" class="size-4" /> Locked with a PIN
                </p>
              </.link>
              <.link
                :if={ProfileAccess.open?(profile, @unlocked)}
                navigate={~p"/profiles/#{profile}"}
                class="min-w-0 flex-1"
              >
                <p class="flex items-center gap-1 font-medium">
                  {profile.name}
                  <.icon
                    :if={Profiles.pin?(profile)}
                    name="hero-lock-open-micro"
                    class="size-4 opacity-60"
                  />
                </p>
                <p class="truncate text-sm opacity-70">
                  {profile.goal_type |> to_string() |> String.capitalize()}: {profile.goal_text ||
                    "no goal yet"} · {length(profile.skills)} skills
                </p>
              </.link>
              <button
                :if={ProfileAccess.open?(profile, @unlocked)}
                type="button"
                phx-click="delete"
                phx-value-id={profile.id}
                data-confirm={"Delete #{profile.name} and their path?"}
                class="btn btn-ghost btn-sm opacity-0 group-hover:opacity-100 focus:opacity-100"
                aria-label={"Delete #{profile.name}"}
              >
                <.icon name="hero-trash" class="size-4" />
              </button>
            </li>
          </ul>
        </section>

        <section class="rounded-box border border-base-300 bg-base-200/40 p-4">
          <h2 class="mb-3 font-semibold">New profile</h2>
          <.link
            id="from-cv"
            navigate={~p"/profiles/from-cv"}
            class="btn btn-outline btn-sm mb-1 w-full"
          >
            <.icon name="hero-document-arrow-up" class="size-4" /> Start from your CV (PDF or Word)
          </.link>
          <.link
            id="from-github"
            navigate={~p"/profiles/from-github"}
            class="btn btn-outline btn-sm mb-1 w-full"
          >
            <.icon name="hero-code-bracket" class="size-4" /> Start from your GitHub
          </.link>
          <p class="mb-3 text-center text-xs opacity-60">or fill it in yourself:</p>
          <.form for={@form} id="profile-form" phx-change="validate" phx-submit="save">
            <.input field={@form[:name]} label="Name" placeholder="e.g. Ada" required />
            <.input
              field={@form[:years_experience]}
              type="number"
              label="Years of experience"
              min="0"
            />
            <.input
              field={@form[:goal_type]}
              type="select"
              label="Goal type"
              options={[{"A role", :role}, {"A project", :project}, {"A new stack", :stack}]}
            />
            <.input
              field={@form[:goal_text]}
              type="textarea"
              label="Goal"
              placeholder="e.g. Become a backend developer with Python, or: build a RAG chatbot for our support team"
            />
            <.button variant="primary" class="w-full" phx-disable-with="Creating…">
              Create profile
            </.button>
          </.form>
        </section>
      </div>
    </Layouts.app>
    """
  end

  @impl true
  def handle_event("validate", %{"profile" => params}, socket) do
    changeset = Profiles.change_profile(%Profile{}, params)
    {:noreply, assign_form(socket, Map.put(changeset, :action, :validate))}
  end

  def handle_event("save", %{"profile" => params}, socket) do
    case Profiles.create_profile(params) do
      {:ok, profile} ->
        {:noreply,
         socket
         |> put_flash(:info, "Profile created. Start by adding the skills you already have.")
         |> push_navigate(to: ~p"/profiles/#{profile}")}

      {:error, changeset} ->
        {:noreply, assign_form(socket, changeset)}
    end
  end

  def handle_event("delete", %{"id" => id}, socket) do
    profile = Profiles.get_profile!(id)

    # The button is hidden for locked profiles, but never trust the client.
    if ProfileAccess.open?(profile, socket.assigns.unlocked) do
      {:ok, _} = Profiles.delete_profile(profile)

      {:noreply,
       socket
       |> stream_delete(:profiles, profile)
       |> assign(:profiles_empty?, Profiles.list_profiles() == [])
       |> put_flash(:info, "Deleted #{profile.name}.")}
    else
      {:noreply, put_flash(socket, :error, "Unlock #{profile.name} with its PIN before deleting it.")}
    end
  end

  defp assign_form(socket, changeset), do: assign(socket, :form, to_form(changeset))
end
