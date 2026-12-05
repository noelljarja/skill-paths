defmodule SkillPaths.ProfilePinTest do
  use SkillPaths.DataCase, async: true

  import SkillPaths.Fixtures

  alias SkillPaths.Profiles
  alias SkillPaths.Profiles.Pin
  alias SkillPaths.Profiles.Profile

  test "a PIN is 4 to 8 digits and must be repeated the same" do
    profile = profile_fixture()

    for bad <- ["123", "123456789", "12a4", " 1234", nil] do
      assert {:error, :invalid_pin} = Profiles.set_pin(profile, bad, bad), inspect(bad)
    end

    assert {:error, :pin_mismatch} = Profiles.set_pin(profile, "1234", "1243")
    assert {:ok, profile} = Profiles.set_pin(profile, "12345678", "12345678")
    assert Profiles.pin?(profile)
  end

  test "only a salted hash is stored, and the PIN never shows in inspect output" do
    {:ok, profile} = Profiles.set_pin(profile_fixture(), "4821", "4821")

    stored = Repo.get!(Profile, profile.id).pin_hash
    assert "pbkdf2-sha256$" <> _ = stored
    refute stored =~ "4821"
    assert Pin.verify("4821", stored)
    refute Pin.verify("4822", stored)
    refute Pin.verify("4821", "not a hash")
    # Same PIN, new salt, different hash.
    refute Pin.hash("4821") == Pin.hash("4821")
    refute inspect(profile) =~ stored
  end

  test "five wrong PINs pause every try for 15 minutes; a right PIN resets the count" do
    {:ok, profile} = Profiles.set_pin(profile_fixture(), "4821", "4821")

    assert {:error, {:wrong_pin, 4}} = Profiles.check_pin(profile, "0000")
    assert {:ok, profile} = Profiles.check_pin(reload(profile), "4821")
    assert profile.pin_failed_attempts == 0

    for left <- [4, 3, 2, 1] do
      assert {:error, {:wrong_pin, ^left}} = Profiles.check_pin(reload(profile), "0000")
    end

    assert {:error, {:locked_out, until}} = Profiles.check_pin(reload(profile), "0000")
    assert DateTime.diff(until, DateTime.utc_now(), :minute) in 14..15
    # Even the right PIN is refused during the pause.
    assert {:error, {:locked_out, ^until}} = Profiles.check_pin(reload(profile), "4821")

    # Once the pause is over, the right PIN works and clears it.
    {:ok, _} = profile |> reload() |> Ecto.Changeset.change(pin_locked_until: ~U[2026-01-01 00:00:00Z]) |> Repo.update()
    assert {:ok, %{pin_locked_until: nil, pin_failed_attempts: 0}} = Profiles.check_pin(reload(profile), "4821")
  end

  test "a new PIN changes the unlock token; removing it opens the profile" do
    profile = profile_fixture()
    assert Profiles.unlock_token(profile) == nil
    assert {:error, :no_pin} = Profiles.check_pin(profile, "1234")

    {:ok, first} = Profiles.set_pin(profile, "4821", "4821")
    {:ok, second} = Profiles.set_pin(first, "4821", "4821")
    refute Profiles.unlock_token(first) == Profiles.unlock_token(second)

    {:ok, removed} = Profiles.remove_pin(second)
    refute Profiles.pin?(removed)
  end

  test "form params can't set the PIN hash directly" do
    profile = profile_fixture()
    {:ok, updated} = Profiles.update_profile(profile, %{"name" => "Ada", "pin_hash" => "pbkdf2-sha256$1$AA==$AA=="})
    assert updated.pin_hash == nil
  end

  defp reload(profile), do: Repo.get!(Profile, profile.id)
end
