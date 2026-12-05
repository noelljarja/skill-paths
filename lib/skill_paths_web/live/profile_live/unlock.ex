defmodule SkillPathsWeb.ProfileLive.Unlock do
  @moduledoc """
  The PIN page for a locked profile. It shows only the profile's name; the
  form posts to `ProfilePinController.unlock/2`, which checks the PIN and
  marks the profile unlocked in the session.
  """
  use SkillPathsWeb, :live_view

  alias SkillPaths.Profiles.Profile
  alias SkillPaths.Repo
  alias SkillPathsWeb.ProfileAccess

  @impl true
  def mount(%{"id" => id} = params, session, socket) do
    profile = Repo.get!(Profile, id)
    to = if params["to"] in ["goal", "path", "jobs"], do: params["to"]

    if ProfileAccess.open?(profile, ProfileAccess.unlocked(session)) do
      {:ok, push_navigate(socket, to: ~p"/profiles/#{profile}")}
    else
      {:ok, assign(socket, page_title: "Locked profile", profile: profile, to: to)}
    end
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

      <section class="mx-auto max-w-sm space-y-4 rounded-box border border-base-300 p-6 text-center">
        <.icon name="hero-lock-closed" class="mx-auto size-10 opacity-60" />
        <div>
          <h1 class="text-xl font-semibold">{@profile.name}</h1>
          <p class="text-sm opacity-75">This profile is protected with a PIN.</p>
        </div>

        <.form
          for={%{}}
          as={:unlock}
          id="unlock-form"
          action={~p"/profiles/#{@profile}/unlock"}
          method="post"
          class="space-y-3"
        >
          <input :if={@to} type="hidden" name="to" value={@to} />
          <label for="pin" class="sr-only">PIN</label>
          <input
            id="pin"
            name="pin"
            type="password"
            inputmode="numeric"
            pattern="[0-9]*"
            maxlength="8"
            autocomplete="off"
            autofocus
            required
            placeholder="PIN"
            class="input w-full text-center text-lg tracking-[0.5em]"
          />
          <button type="submit" class="btn btn-primary w-full">
            <.icon name="hero-lock-open" class="size-4" /> Unlock
          </button>
        </.form>
        <p class="text-xs opacity-60">
          It stays unlocked in this browser until you close it or lock it again.
        </p>
      </section>
    </Layouts.app>
    """
  end
end
