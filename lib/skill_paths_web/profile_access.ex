defmodule SkillPathsWeb.ProfileAccess do
  @moduledoc """
  Keeps PIN-protected profiles private.

  The session (a signed cookie that ends when the browser closes) keeps
  `"unlocked_profiles"`: profile id => the PIN's fingerprint at unlock time.
  A profile is open in this browser when it has no PIN, or when that
  fingerprint still matches; a new PIN changes it, so other browsers that
  unlocked the old one are locked out again.

  The profile pages use `on_mount {SkillPathsWeb.ProfileAccess,
  :require_unlocked}`; a locked profile sends the visitor to its PIN page.
  Only `SkillPathsWeb.ProfilePinController` writes the session.
  """
  use SkillPathsWeb, :verified_routes

  import Plug.Conn, only: [get_session: 2, put_session: 3]

  alias SkillPaths.Profiles
  alias SkillPaths.Profiles.Profile
  alias SkillPaths.Repo

  @session_key "unlocked_profiles"

  @doc "The unlocked-profiles map from a session map or a conn."
  @spec unlocked(map() | Plug.Conn.t()) :: %{String.t() => String.t()}
  def unlocked(%Plug.Conn{} = conn), do: get_session(conn, @session_key) || %{}
  def unlocked(%{} = session), do: Map.get(session, @session_key) || %{}

  @doc "True when this visitor may see the profile."
  @spec open?(Profile.t(), %{String.t() => String.t()}) :: boolean()
  def open?(%Profile{} = profile, unlocked) do
    case Profiles.unlock_token(profile) do
      nil -> true
      token -> Plug.Crypto.secure_compare(Map.get(unlocked, to_string(profile.id), ""), token)
    end
  end

  @doc "Marks the profile unlocked (with its current PIN) in the session."
  @spec put_unlocked(Plug.Conn.t(), Profile.t()) :: Plug.Conn.t()
  def put_unlocked(conn, %Profile{} = profile) do
    put_session(conn, @session_key, Map.put(unlocked(conn), to_string(profile.id), Profiles.unlock_token(profile)))
  end

  @doc "Forgets the profile in the session, so it's locked again here."
  @spec drop_unlocked(Plug.Conn.t(), Profile.t()) :: Plug.Conn.t()
  def drop_unlocked(conn, %Profile{id: id}),
    do: put_session(conn, @session_key, Map.delete(unlocked(conn), to_string(id)))

  @doc false
  def on_mount(:require_unlocked, %{"id" => id}, session, socket) do
    case Repo.get(Profile, id) do
      # An unknown id falls through to the page, which answers 404.
      nil ->
        {:cont, socket}

      profile ->
        if open?(profile, unlocked(session)),
          do: {:cont, socket},
          else: {:halt, Phoenix.LiveView.redirect(socket, to: unlock_path(profile, socket.view))}
    end
  end

  # Back to the page that was asked for, once unlocked.
  defp unlock_path(profile, SkillPathsWeb.ProfileLive.Goal), do: ~p"/profiles/#{profile}/unlock?to=goal"
  defp unlock_path(profile, SkillPathsWeb.ProfileLive.Path), do: ~p"/profiles/#{profile}/unlock?to=path"
  defp unlock_path(profile, SkillPathsWeb.ProfileLive.Jobs), do: ~p"/profiles/#{profile}/unlock?to=jobs"
  defp unlock_path(profile, _view), do: ~p"/profiles/#{profile}/unlock"
end
