defmodule SkillPaths.Repo.Migrations.CreateProfilesGoalsAndPaths do
  use Ecto.Migration

  # Skill ids reference the compiled skill graph (SkillPaths.Skills), not a
  # table, so `skill_id` columns are plain integers validated in changesets.
  def change do
    create table(:profiles) do
      add :name, :string, null: false
      add :years_experience, :integer, null: false, default: 0
      add :goal_type, :string, null: false, default: "role"
      add :goal_text, :text

      timestamps(type: :utc_datetime)
    end

    create table(:profile_skills) do
      add :profile_id, references(:profiles, on_delete: :delete_all), null: false
      add :skill_id, :integer, null: false
      add :level, :integer, null: false
      add :years, :integer, null: false, default: 0

      timestamps(type: :utc_datetime)
    end

    create unique_index(:profile_skills, [:profile_id, :skill_id])

    create table(:target_skills) do
      add :profile_id, references(:profiles, on_delete: :delete_all), null: false
      add :skill_id, :integer, null: false
      add :target_level, :integer, null: false
      add :source, :string, null: false
      add :excluded, :boolean, null: false, default: false
      add :reason, :text

      timestamps(type: :utc_datetime)
    end

    create unique_index(:target_skills, [:profile_id, :skill_id])

    create table(:learning_paths) do
      add :profile_id, references(:profiles, on_delete: :delete_all), null: false
      add :version, :integer, null: false
      add :status, :string, null: false, default: "active"
      add :generated_by, :string, null: false
      add :llm_notes, :text

      timestamps(type: :utc_datetime)
    end

    create unique_index(:learning_paths, [:profile_id, :version])

    create table(:path_steps) do
      add :learning_path_id, references(:learning_paths, on_delete: :delete_all), null: false
      add :skill_id, :integer, null: false
      add :position, :integer, null: false
      add :from_level, :integer, null: false
      add :to_level, :integer, null: false
      add :title, :string, null: false
      add :summary, :text
      add :project, :text
      add :resources, {:array, :string}
      add :est_hours, :integer, null: false
      add :status, :string, null: false, default: "pending"
      add :evidence, :text
      add :completed_at, :utc_datetime

      timestamps(type: :utc_datetime)
    end

    create index(:path_steps, [:learning_path_id, :position])
  end
end
