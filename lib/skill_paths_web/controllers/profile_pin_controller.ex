defmodule SkillPathsWeb.ProfilePinController do
  @moduledoc """
  The only place that changes who can open a profile: unlocking with the
  PIN, setting, changing or removing it, and locking it again. These are
  plain form posts (not LiveView events) because they write the session
  cookie. Every action re-checks access itself; none trusts the page that
  sent the form.
  """
  use SkillPathsWeb, :controller

  alias SkillPaths.Profiles
  alias SkillPaths.Profiles.Profile
  alias SkillPaths.Repo
  alias SkillPathsWeb.ProfileAccess

  plug :load_profile

  def unlock(conn, params) do
    profile = conn.assigns.profile

    case Profiles.check_pin(profile, params["pin"]) do
      {:ok, profile} ->
        conn |> ProfileAccess.put_unlocked(profile) |> redirect(to: return_path(profile, params["to"]))

      {:error, :no_pin} ->
        redirect(conn, to: return_path(profile, params["to"]))

      {:error, reason} ->
        conn |> put_flash(:error, describe(reason)) |> redirect(to: unlock_page(profile, params["to"]))
    end
  end

  # Set a first PIN, or change it (which needs the current one).
  def set(conn, params) do
    profile = conn.assigns.profile

    with :ok <- require_open(conn, profile),
         {:ok, profile} <- confirm_current(profile, params["current_pin"]),
         {:ok, profile} <- Profiles.set_pin(profile, params["pin"], params["pin_confirmation"]) do
      conn
      |> ProfileAccess.put_unlocked(profile)
      |> put_flash(:info, "PIN saved. Anyone else now needs it to open this profile.")
      |> redirect(to: ~p"/profiles/#{profile}")
    else
      {:error, reason} -> refuse(conn, profile, reason)
    end
  end

  def remove(conn, params) do
    profile = conn.assigns.profile

    with :ok <- require_open(conn, profile),
         {:ok, profile} <- confirm_current(profile, params["current_pin"]),
         {:ok, profile} <- Profiles.remove_pin(profile) do
      conn
      |> ProfileAccess.drop_unlocked(profile)
      |> put_flash(:info, "PIN removed. Anyone can open this profile again.")
      |> redirect(to: ~p"/profiles/#{profile}")
    else
      {:error, reason} -> refuse(conn, profile, reason)
    end
  end

  def lock(conn, _params) do
    conn
    |> ProfileAccess.drop_unlocked(conn.assigns.profile)
    |> put_flash(:info, "#{conn.assigns.profile.name} is locked on this browser.")
    |> redirect(to: ~p"/")
  end

  # An unknown id raises Ecto.NoResultsError, which Phoenix answers with a 404.
  defp load_profile(conn, _opts), do: assign(conn, :profile, Repo.get!(Profile, conn.params["id"]))

  defp require_open(conn, profile) do
    if ProfileAccess.open?(profile, ProfileAccess.unlocked(conn)), do: :ok, else: {:error, :locked}
  end

  # Changing or removing a PIN asks for it again, so an unlocked browser left
  # open can't be used to take the profile over. Wrong tries count towards
  # the lockout like any other.
  defp confirm_current(profile, current) do
    if Profiles.pin?(profile), do: Profiles.check_pin(profile, current), else: {:ok, profile}
  end

  defp refuse(conn, profile, :locked), do: redirect(conn, to: unlock_page(profile, nil))

  defp refuse(conn, profile, reason) do
    conn |> put_flash(:error, describe(reason)) |> redirect(to: ~p"/profiles/#{profile}")
  end

  defp describe(:invalid_pin), do: "A PIN is 4 to 8 digits."
  defp describe(:pin_mismatch), do: "The two PINs don't match."
  defp describe({:wrong_pin, 0}), do: "Wrong PIN."
  defp describe({:wrong_pin, 1}), do: "Wrong PIN. 1 try left before a 15-minute pause."
  defp describe({:wrong_pin, left}), do: "Wrong PIN. #{left} tries left before a 15-minute pause."

  defp describe({:locked_out, until}) do
    "Too many wrong PINs. Try again after #{Calendar.strftime(until, "%H:%M")} UTC."
  end

  # Only the profile's own pages are valid places to return to.
  defp return_path(profile, "goal"), do: ~p"/profiles/#{profile}/goal"
  defp return_path(profile, "path"), do: ~p"/profiles/#{profile}/path"
  defp return_path(profile, "jobs"), do: ~p"/profiles/#{profile}/jobs"
  defp return_path(profile, _to), do: ~p"/profiles/#{profile}"

  defp unlock_page(profile, to) when to in ["goal", "path", "jobs"], do: ~p"/profiles/#{profile}/unlock?to=#{to}"
  defp unlock_page(profile, _to), do: ~p"/profiles/#{profile}/unlock"
end
