defmodule SkillPaths.Repo.Migrations.CreateCourseLists do
  use Ecto.Migration

  # Free courses and videos found for one skill at one target level. Shared by
  # every path that has a step to that level, so the AI and the link checks
  # run once per skill and level, not on every page view.
  def change do
    create table(:course_lists) do
      add :skill_id, :integer, null: false
      add :level, :integer, null: false
      add :items, {:array, :map}, null: false, default: []
      add :source, :string
      add :by_ai, :boolean, null: false, default: false

      timestamps(type: :utc_datetime)
    end

    create unique_index(:course_lists, [:skill_id, :level])
  end
end
