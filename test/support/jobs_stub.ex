defmodule SkillPaths.JobsStub do
  @moduledoc """
  A stand-in for the three job APIs (Remotive, Jobicy, Himalayas) in tests.
  Each answers with a few fictional jobs: some worldwide, some limited to one
  country or expired (which must be dropped), and one unrelated job. Every
  request is reported to the test process as `{:jobs, host, query}`.

  `stub(%{"jobicy.com" => 500})` makes a host fail with that status.
  """

  import Plug.Conn

  def future, do: DateTime.utc_now() |> DateTime.shift(day: 30) |> DateTime.to_iso8601()
  def past, do: DateTime.utc_now() |> DateTime.shift(day: -1) |> DateTime.to_iso8601()
  def recent, do: DateTime.utc_now() |> DateTime.shift(day: -2) |> DateTime.truncate(:second)

  def remotive do
    %{
      "jobs" => [
        %{
          "id" => 101,
          "url" => "https://remotive.com/remote-jobs/software-dev/senior-react-developer-101",
          "title" => "Senior React Developer",
          "company_name" => "Northwind",
          "category" => "Software Development",
          "tags" => ["react", "javascript", "typescript"],
          "candidate_required_location" => "Worldwide",
          "salary" => "$70k - $90k",
          "publication_date" => recent() |> DateTime.to_naive() |> NaiveDateTime.to_iso8601(),
          "description" => "<p>Build UIs with <strong>React</strong> &amp; JavaScript.</p><ul><li>TypeScript</li></ul>"
        },
        %{
          "id" => 102,
          "url" => "https://remotive.com/remote-jobs/software-dev/react-engineer-102",
          "title" => "React Engineer",
          "company_name" => "Contoso",
          "tags" => ["react"],
          "candidate_required_location" => "USA Only",
          "description" => "<p>React and JavaScript.</p>"
        },
        %{
          "id" => 103,
          "url" => "https://remotive.com/remote-jobs/finance/accountant-103",
          "title" => "Accountant",
          "company_name" => "Ledgerly",
          "tags" => ["accounting"],
          "candidate_required_location" => "Worldwide",
          "description" => "<p>Spreadsheets and month-end close.</p>"
        }
      ]
    }
  end

  def jobicy do
    %{
      "jobs" => [
        %{
          "id" => 201,
          "url" => "https://jobicy.com/jobs/201-frontend-engineer",
          "jobTitle" => "Frontend Engineer",
          "companyName" => "Fabrikam",
          "jobIndustry" => ["Programming"],
          "jobGeo" => "Anywhere",
          "jobDescription" => "<p>We use React, JavaScript and CSS every day.</p>",
          "pubDate" => DateTime.to_iso8601(recent()),
          "expiryDate" => future(),
          "salaryMin" => 60_000,
          "salaryMax" => 80_000,
          "salaryCurrency" => "USD",
          "salaryPeriod" => "yearly"
        },
        %{
          "id" => 202,
          "url" => "https://jobicy.com/jobs/202-old-react-job",
          "jobTitle" => "React Developer (closed)",
          "companyName" => "Oldco",
          "jobGeo" => "Anywhere",
          "jobDescription" => "<p>React and JavaScript.</p>",
          "expiryDate" => past()
        }
      ]
    }
  end

  def himalayas do
    %{
      "jobs" => [
        %{
          "guid" => "hm-301",
          "title" => "JavaScript Engineer",
          "companyName" => "Tailspin",
          "applicationLink" => "https://himalayas.app/companies/tailspin/jobs/javascript-engineer",
          "categories" => ["JavaScript-Developer"],
          "locationRestrictions" => [],
          "description" => "<p>Node.js and React.</p>",
          "pubDate" => DateTime.to_unix(recent()),
          "expiryDate" => DateTime.to_unix(DateTime.shift(DateTime.utc_now(), day: 30))
        },
        %{
          "guid" => "hm-302",
          "title" => "React Developer",
          "companyName" => "Localco",
          "applicationLink" => "https://himalayas.app/companies/localco/jobs/react-developer",
          "categories" => ["React-Developer"],
          "locationRestrictions" => ["United States"],
          "description" => "<p>React.</p>"
        }
      ]
    }
  end

  def stub(failing \\ %{}) do
    test = self()

    Req.Test.stub(SkillPaths.Jobs, fn conn ->
      send(test, {:jobs, conn.host, conn.query_string})

      case Map.fetch(failing, conn.host) do
        {:ok, status} -> send_resp(conn, status, "unavailable")
        :error -> Req.Test.json(conn, body(conn.host))
      end
    end)
  end

  defp body("remotive.com"), do: remotive()
  defp body("jobicy.com"), do: jobicy()
  defp body("himalayas.app"), do: himalayas()
end
