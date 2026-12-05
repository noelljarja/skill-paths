defmodule SkillPaths.Repo.Migrations.AddGithubUrlToProfiles do
  use Ecto.Migration

  # The learner's GitHub profile, stored normalised (https://github.com/<user>).
  def change do
    alter table(:profiles) do
      add :github_url, :string
    end
  end
end
