defmodule SkillPaths.Repo.Migrations.AddPinToProfiles do
  use Ecto.Migration

  # An optional PIN that locks a profile. Only a salted PBKDF2 hash is kept,
  # plus a failed-attempt counter for the lockout that makes guessing slow.
  def change do
    alter table(:profiles) do
      add :pin_hash, :string
      add :pin_failed_attempts, :integer, null: false, default: 0
      add :pin_locked_until, :utc_datetime
    end
  end
end
