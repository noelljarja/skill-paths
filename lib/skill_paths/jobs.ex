defmodule SkillPaths.Jobs do
  @moduledoc """
  Tab 4: worldwide remote jobs that fit a learner, once they have finished
  every step of their path (done, not skipped).

  Jobs come from public APIs (`Jobs.Sources`, cached by `Jobs.Cache`) and
  are matched to the learner's skills by `Jobs.Match`. No AI is involved:
  in testing, AI-picked jobs weren't reliable, and a deterministic match
  can say exactly why each job is shown.
  """

  alias SkillPaths.Jobs.Match
  alias SkillPaths.Jobs.Sources
  alias SkillPaths.Paths.LearningPath
  alias SkillPaths.Profiles
  alias SkillPaths.Profiles.Profile
  alias SkillPaths.Skills

  @doc "Where learners can apply to join Proxify (shown above the results)."
  def proxify_url, do: "https://talent.proxify.io/apply?referrer_id=5b39efee"

  @doc "True when there's a path and every step is done. An empty path counts as done."
  @spec unlocked?(LearningPath.t() | nil) :: boolean()
  def unlocked?(nil), do: false
  def unlocked?(%LearningPath{steps: steps}), do: Enum.all?(steps, &(&1.status == :done))

  @doc "What still stands between the learner and the jobs: step counts and skipped steps."
  @spec blockers(LearningPath.t()) :: %{
          done: non_neg_integer(),
          total: non_neg_integer(),
          pending: non_neg_integer(),
          skipped: list()
        }
  def blockers(%LearningPath{steps: steps}) do
    %{
      done: Enum.count(steps, &(&1.status == :done)),
      total: length(steps),
      pending: Enum.count(steps, &(&1.status == :pending)),
      skipped: Enum.filter(steps, &(&1.status == :skipped))
    }
  end

  @type found :: %{results: [Match.result()], answered: [atom()], failed: [atom()]}

  @doc """
  Matching jobs for the profile. Searches use the skills the path taught
  first, then the learner's strongest skills. `:req_options` go to Req.
  """
  @spec find(Profile.t(), LearningPath.t(), keyword()) :: found()
  def find(%Profile{} = profile, %LearningPath{steps: steps}, opts \\ []) do
    levels = Profiles.skill_levels(profile)
    learned = steps |> Enum.map(& &1.skill_id) |> Enum.uniq()
    {jobs, answered, failed} = Sources.fetch_all(search_terms(levels, learned), opts)
    %{results: Match.rank(jobs, levels, learned), answered: answered, failed: failed}
  end

  @doc false
  # Public for tests: skill names to search for, most relevant first.
  def search_terms(levels, learned) do
    strongest = levels |> Enum.sort_by(fn {id, level} -> {-level, id} end) |> Enum.map(&elem(&1, 0))

    (learned ++ strongest)
    |> Enum.uniq()
    |> Enum.map(&search_term(Skills.name(&1)))
    |> Enum.uniq()
    |> Enum.take(5)
  end

  # Job boards say "React" and "Vue" more often than the graph's "React.js".
  defp search_term(name) when name in ["React.js", "Vue.js"], do: String.replace_suffix(name, ".js", "")
  defp search_term("Golang"), do: "Go"
  defp search_term(name), do: name
end
