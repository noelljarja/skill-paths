defmodule SkillPaths.Jobs.Match do
  @moduledoc """
  Ranks jobs against a learner's skills, without AI.

  A job counts when it shares a skill with the learner in its title, or at
  least two skills anywhere. Its score adds up:

    * the learner's level in each shared skill, doubled when the skill is
      in the job title;
    * coverage (shared skills ÷ the job's skills) × 5;
    * 3 per skill the learner just learned on their path;
    * up to 1 for a job published in the last 30 days.

  At most 3 jobs per company are kept. Every result carries what it matched, what else the job asks for, and
  which just-learned skills it uses, so the page can say why it's there.
  """

  alias SkillPaths.Jobs.Job

  @per_company 3

  @type result :: %{
          job: Job.t(),
          score: float(),
          matched: [integer()],
          missing: [integer()],
          learned: [integer()]
        }

  @doc """
  The best `limit` jobs for `levels` (`%{skill_id => level}`), boosting the
  skills in `learned`.
  """
  @spec rank([Job.t()], %{integer() => integer()}, [integer()], pos_integer()) :: [result()]
  def rank(jobs, levels, learned, limit \\ 30) do
    jobs
    |> Enum.map(&score(&1, levels, MapSet.new(learned)))
    |> Enum.reject(&is_nil/1)
    |> Enum.sort_by(&{-&1.score, sort_time(&1.job)})
    |> cap_per_company()
    |> Enum.take(limit)
  end

  # At most @per_company jobs per company, so one big hirer can't fill the page.
  defp cap_per_company(results) do
    results
    |> Enum.map_reduce(%{}, fn %{job: job} = result, seen ->
      company = String.downcase(job.company || job.id)
      count = Map.get(seen, company, 0)
      {if(count < @per_company, do: result), Map.put(seen, company, count + 1)}
    end)
    |> elem(0)
    |> Enum.reject(&is_nil/1)
  end

  defp score(%Job{skill_ids: skill_ids} = job, levels, learned) do
    matched = Enum.filter(skill_ids, &Map.has_key?(levels, &1))
    in_title = Enum.filter(matched, &(&1 in job.title_skill_ids))

    if in_title != [] or length(matched) >= 2 do
      just_learned = Enum.filter(matched, &MapSet.member?(learned, &1))
      strength = Enum.sum_by(matched, &(levels[&1] * if(&1 in in_title, do: 2, else: 1)))
      coverage = length(matched) / max(length(skill_ids), 1)

      %{
        job: job,
        score: strength + coverage * 5 + length(just_learned) * 3 + recency(job.published_at),
        matched: matched,
        missing: skill_ids -- matched,
        learned: just_learned
      }
    end
  end

  defp recency(nil), do: 0.0
  defp recency(published_at), do: max(0.0, 1 - DateTime.diff(DateTime.utc_now(), published_at, :day) / 30)

  # Newer first among equal scores.
  defp sort_time(%Job{published_at: nil}), do: 0
  defp sort_time(%Job{published_at: time}), do: -DateTime.to_unix(time)
end
