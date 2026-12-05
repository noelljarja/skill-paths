defmodule SkillPathsWeb.ProfilePinFlowTest do
  @moduledoc """
  A PIN-protected profile, seen from the owner's browser and from someone
  else's. Each "browser" is its own conn with its own session cookie.
  """
  use SkillPathsWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import SkillPaths.Fixtures

  alias SkillPaths.Profiles

  setup %{conn: conn} do
    profile = profile_fixture(name: "Ada", goal_text: "Secret goal")
    owner = post(conn, ~p"/profiles/#{profile}/pin", %{"pin" => "4821", "pin_confirmation" => "4821"})
    %{profile: profile, owner: owner}
  end

  test "setting a PIN keeps the owner in and shows the lock controls", %{owner: owner, profile: profile} do
    assert redirected_to(owner) == ~p"/profiles/#{profile}"
    assert Phoenix.Flash.get(owner.assigns.flash, :info) =~ "PIN saved"

    {:ok, view, _html} = live(owner, ~p"/profiles/#{profile}")
    assert has_element?(view, "#pin-status", "Protected with a PIN")
    assert has_element?(view, "#lock-profile")
  end

  test "someone else is sent to the PIN page and sees only the name", %{profile: profile} do
    other = build_conn()

    assert {:error, {:redirect, %{to: to}}} = live(other, ~p"/profiles/#{profile}")
    assert to == ~p"/profiles/#{profile}/unlock"
    assert {:error, {:redirect, %{to: to}}} = live(other, ~p"/profiles/#{profile}/path")
    assert to == ~p"/profiles/#{profile}/unlock?to=path"
    assert {:error, {:redirect, %{to: to}}} = live(other, ~p"/profiles/#{profile}/jobs")
    assert to == ~p"/profiles/#{profile}/unlock?to=jobs"

    {:ok, index, html} = live(other, ~p"/")
    assert html =~ "Ada"
    assert html =~ "Locked with a PIN"
    refute html =~ "Secret goal"
    refute has_element?(index, "button[phx-click=delete]")

    # Deleting by sending the event anyway is refused.
    assert render_hook(index, "delete", %{"id" => to_string(profile.id)}) =~ "Unlock Ada with its PIN"
    assert Profiles.get_profile!(profile.id)
  end

  test "a wrong PIN says how many tries are left; the right one opens the page asked for", %{profile: profile} do
    other = post(build_conn(), ~p"/profiles/#{profile}/unlock", %{"pin" => "0000", "to" => "path"})
    assert redirected_to(other) == ~p"/profiles/#{profile}/unlock?to=path"
    assert Phoenix.Flash.get(other.assigns.flash, :error) =~ "4 tries left"

    other = post(other, ~p"/profiles/#{profile}/unlock", %{"pin" => "4821", "to" => "path"})
    assert redirected_to(other) == ~p"/profiles/#{profile}/path"
    assert {:ok, _view, _html} = live(other, ~p"/profiles/#{profile}/path")

    # A "to" that isn't one of the profile's pages is ignored.
    other = post(build_conn(), ~p"/profiles/#{profile}/unlock", %{"pin" => "4821", "to" => "https://evil.example"})
    assert redirected_to(other) == ~p"/profiles/#{profile}"
  end

  test "changing the PIN locks out browsers that unlocked the old one", %{owner: owner, profile: profile} do
    other = post(build_conn(), ~p"/profiles/#{profile}/unlock", %{"pin" => "4821"})
    assert {:ok, _view, _html} = live(other, ~p"/profiles/#{profile}")

    # Changing needs the current PIN, even in the owner's unlocked browser.
    owner =
      post(owner, ~p"/profiles/#{profile}/pin", %{"current_pin" => "1111", "pin" => "5555", "pin_confirmation" => "5555"})

    assert Phoenix.Flash.get(owner.assigns.flash, :error) =~ "Wrong PIN"

    owner =
      post(owner, ~p"/profiles/#{profile}/pin", %{"current_pin" => "4821", "pin" => "5555", "pin_confirmation" => "5555"})

    assert Phoenix.Flash.get(owner.assigns.flash, :info) =~ "PIN saved"
    assert {:ok, _view, _html} = live(owner, ~p"/profiles/#{profile}")

    assert {:error, {:redirect, %{to: to}}} = live(other, ~p"/profiles/#{profile}")
    assert to == ~p"/profiles/#{profile}/unlock"
  end

  test "a locked browser can't set, change or remove the PIN", %{profile: profile} do
    other = post(build_conn(), ~p"/profiles/#{profile}/pin", %{"pin" => "9999", "pin_confirmation" => "9999"})
    assert redirected_to(other) == ~p"/profiles/#{profile}/unlock"

    other = delete(build_conn(), ~p"/profiles/#{profile}/pin", %{"current_pin" => "4821"})
    assert redirected_to(other) == ~p"/profiles/#{profile}/unlock"

    assert profile.id |> Profiles.get_profile!() |> Profiles.check_pin("4821") |> elem(0) == :ok
  end

  test "locking and removing the PIN", %{owner: owner, profile: profile} do
    owner = post(owner, ~p"/profiles/#{profile}/lock")
    assert redirected_to(owner) == ~p"/"
    assert {:error, {:redirect, _}} = live(owner, ~p"/profiles/#{profile}")

    owner = post(owner, ~p"/profiles/#{profile}/unlock", %{"pin" => "4821"})
    owner = delete(owner, ~p"/profiles/#{profile}/pin", %{"current_pin" => "4821"})
    assert Phoenix.Flash.get(owner.assigns.flash, :info) =~ "PIN removed"

    {:ok, view, _html} = live(build_conn(), ~p"/profiles/#{profile}")
    assert has_element?(view, "#pin-set-form")
  end
end
