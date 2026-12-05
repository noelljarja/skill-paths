defmodule SkillPaths.Jobs.Sources do
  @moduledoc """
  The three public job APIs, each kept to worldwide remote jobs:

    * Remotive (`candidate_required_location` "Worldwide"/"Anywhere"): the
      whole free feed in one call;
    * Jobicy (`geo=anywhere`): one search for the learner's top skills;
    * Himalayas (`worldwide=true`, empty `locationRestrictions`): one search
      per top skill.

  Expired jobs are dropped. Each job's graph skills are found here, once
  per fetch, from its title, tags and description, with the same matching
  the CV and GitHub readers use (no AI). Answers go through `Jobs.Cache`.
  """

  alias SkillPaths.CV
  alias SkillPaths.Jobs.Cache
  alias SkillPaths.Jobs.Job
  alias SkillPaths.Skills.Terms

  @remotive "https://remotive.com/api/remote-jobs"
  @jobicy "https://jobicy.com/api/jobs"
  @himalayas "https://himalayas.app/jobs/api/search"
  @max_text 4_000
  @fetch_timeout 15_000

  @doc """
  Jobs from every source for the given search terms (skill names). Returns
  `{jobs, answered_sources, failed_sources}`; a failing source is left out.
  """
  @spec fetch_all([String.t()], keyword()) :: {[Job.t()], [Job.source()], [Job.source()]}
  def fetch_all(terms, opts \\ []) do
    requests =
      [{:remotive, :all}, {:jobicy, Enum.take(terms, 5)}] ++
        Enum.map(Enum.take(terms, 3), &{:himalayas, &1})

    results =
      requests
      |> Task.async_stream(fn request -> {request, Cache.fetch(request, fn -> fetch(request, opts) end)} end,
        max_concurrency: 5,
        timeout: @fetch_timeout,
        on_timeout: :kill_task
      )
      |> Enum.zip(requests)
      |> Enum.map(fn
        {{:ok, {_request, result}}, {source, _query}} -> {source, result}
        {{:exit, _reason}, {source, _query}} -> {source, {:error, :timeout}}
      end)

    jobs = for {_source, {:ok, jobs}} <- results, job <- jobs, do: job
    answered = for {source, {:ok, _jobs}} <- results, uniq: true, do: source
    failed = for({source, {:error, _}} <- results, uniq: true, do: source) -- answered

    {Enum.uniq_by(jobs, &dedupe_key/1), answered, failed}
  end

  # The same job is often on several boards.
  defp dedupe_key(job), do: {String.downcase(job.title), String.downcase(job.company || "")}

  @doc false
  # Public for tests: one uncached request.
  def fetch({:remotive, :all}, opts) do
    with {:ok, %{"jobs" => jobs}} <- get(@remotive, [], opts) do
      {:ok, jobs |> Enum.filter(&worldwide_label?(&1["candidate_required_location"])) |> Enum.map(&remotive/1)}
    end
  end

  def fetch({:jobicy, tags}, opts) do
    params = [geo: "anywhere", count: 100] ++ if(tags == [], do: [], else: [tag: Enum.join(tags, ",")])

    with {:ok, %{"jobs" => jobs}} <- get(@jobicy, params, opts) do
      {:ok,
       jobs
       |> Enum.filter(&(worldwide_label?(&1["jobGeo"]) and not expired?(&1["expiryDate"])))
       |> Enum.map(&jobicy/1)}
    end
  end

  def fetch({:himalayas, term}, opts) do
    params = [q: term, worldwide: true, sort: "relevant", page: 1]

    with {:ok, %{"jobs" => jobs}} <- get(@himalayas, params, opts) do
      {:ok,
       jobs
       |> Enum.filter(&(&1["locationRestrictions"] in [nil, []] and not expired?(&1["expiryDate"])))
       |> Enum.map(&himalayas/1)}
    end
  end

  defp worldwide_label?(label), do: is_binary(label) and label =~ ~r/\b(worldwide|anywhere)\b/i

  defp expired?(value) do
    case datetime(value) do
      nil -> false
      time -> DateTime.before?(time, DateTime.utc_now())
    end
  end

  # --- parsing ---------------------------------------------------------------

  defp remotive(json) do
    tags = List.wrap(json["tags"]) ++ List.wrap(json["category"])

    build(:remotive, json["id"], json["title"], json["description"], tags,
      company: json["company_name"],
      url: json["url"],
      location: json["candidate_required_location"],
      salary: blank_to_nil(json["salary"]),
      published_at: datetime(json["publication_date"])
    )
  end

  defp jobicy(json) do
    build(
      :jobicy,
      json["id"],
      json["jobTitle"],
      json["jobDescription"] || json["jobExcerpt"],
      List.wrap(json["jobIndustry"]),
      company: json["companyName"],
      url: json["url"],
      location: "Anywhere",
      salary: salary(json["salaryMin"], json["salaryMax"], json["salaryCurrency"], json["salaryPeriod"]),
      published_at: datetime(json["pubDate"])
    )
  end

  defp himalayas(json) do
    # Categories are slugs ("Python-Developer"); spaces let the skill matcher read them.
    tags = Enum.map(List.wrap(json["categories"]), &String.replace(&1, "-", " "))

    build(:himalayas, json["guid"] || json["applicationLink"], json["title"], json["description"], tags,
      company: json["companyName"],
      url: json["applicationLink"],
      location: "Worldwide",
      salary: salary(json["minSalary"], json["maxSalary"], json["currency"], json["salaryPeriod"]),
      published_at: datetime(json["pubDate"])
    )
  end

  defp build(source, id, title, description, tags, fields) do
    title = title |> to_string() |> String.trim()
    tags = tags |> Enum.filter(&is_binary/1) |> Enum.map(&String.trim/1) |> Enum.reject(&(&1 == ""))
    text = description |> plain_text() |> String.slice(0, @max_text)
    title_ids = scan_ids(title)
    tag_ids = tags |> Enum.map(&Terms.lookup/1) |> Enum.reject(&is_nil/1)

    struct!(
      Job,
      [
        id: "#{source}:#{id}",
        source: source,
        title: title,
        tags: tags,
        title_skill_ids: title_ids,
        skill_ids: Enum.uniq(title_ids ++ tag_ids ++ scan_ids(Enum.join(tags, ", ") <> "\n" <> text))
      ] ++ Enum.reject(fields, fn {_key, value} -> is_nil(value) end)
    )
  end

  defp scan_ids(text), do: Enum.map(CV.Scan.read(text).skills, & &1.skill_id)

  @doc false
  # Public for tests: HTML to plain text.
  def plain_text(nil), do: ""

  def plain_text(html) when is_binary(html) do
    html
    |> String.replace(~r/<(script|style)\b.*?<\/\1>/is, " ")
    |> String.replace(~r/<\/?(p|div|li|br|h\d|ul|ol|tr)\b[^>]*>/i, "\n")
    |> String.replace(~r/<[^>]+>/, " ")
    |> unescape()
    # Not \v: in PCRE it matches newlines too.
    |> String.replace(~r/[ \t\r\f]+/, " ")
    |> String.replace(~r/\s*\n\s*/, "\n")
    |> String.trim()
  end

  defp unescape(text) do
    Regex.replace(~r/&(#x[0-9a-fA-F]+|#\d+|amp|lt|gt|quot|apos|nbsp|#39);/, text, fn _, entity ->
      case entity do
        "amp" -> "&"
        "lt" -> "<"
        "gt" -> ">"
        "quot" -> "\""
        "apos" -> "'"
        "nbsp" -> " "
        "#x" <> hex -> codepoint(String.to_integer(hex, 16))
        "#" <> dec -> codepoint(String.to_integer(dec))
      end
    end)
  end

  defp codepoint(cp) when cp in 0x20..0xD7FF or cp in 0xE000..0x10FFFF, do: <<cp::utf8>>
  defp codepoint(_cp), do: " "

  defp salary(min, max, currency, period) do
    case amount(min) do
      low when is_integer(low) ->
        high = amount(max)
        range = if high && high != low, do: "#{format(low)}–#{format(high)}", else: format(low)
        Enum.join(Enum.reject([currency, range, period && "/ #{period}"], &is_nil/1), " ")

      _ ->
        nil
    end
  end

  defp amount(value) when is_integer(value) and value > 0, do: value
  defp amount(value) when is_float(value) and value > 0, do: round(value)

  defp amount(value) when is_binary(value) do
    case Integer.parse(value) do
      {int, _rest} when int > 0 -> int
      _ -> nil
    end
  end

  defp amount(_value), do: nil

  defp format(n) when n >= 1000,
    do: n |> Integer.to_string() |> String.reverse() |> String.replace(~r/(\d{3})(?=\d)/, "\\1,") |> String.reverse()

  defp format(n), do: Integer.to_string(n)

  # ISO 8601 (with or without offset, assumed UTC) or Unix seconds.
  defp datetime(value) when is_integer(value), do: DateTime.from_unix!(value)

  defp datetime(value) when is_binary(value) do
    case DateTime.from_iso8601(value) do
      {:ok, time, _offset} ->
        time

      _ ->
        case NaiveDateTime.from_iso8601(value) do
          {:ok, naive} -> DateTime.from_naive!(naive, "Etc/UTC")
          _ -> nil
        end
    end
  end

  defp datetime(_value), do: nil

  defp blank_to_nil(value) when is_binary(value), do: if(String.trim(value) == "", do: nil, else: String.trim(value))
  defp blank_to_nil(_value), do: nil

  defp get(url, params, opts) do
    case Req.get(req(opts), url: url, params: params, headers: [{"user-agent", "SkillPaths (job matching)"}]) do
      {:ok, %Req.Response{status: 200, body: %{} = body}} -> {:ok, body}
      {:ok, %Req.Response{status: status}} -> {:error, {:http, status}}
      {:error, _exception} -> {:error, :unreachable}
    end
  end

  defp req(opts) do
    [retry: false, receive_timeout: 10_000, connect_options: [timeout: 5_000]]
    |> Req.new()
    |> Req.merge(Keyword.get(Application.get_env(:skill_paths, SkillPaths.Jobs, []), :req_options, []))
    |> Req.merge(Keyword.get(opts, :req_options, []))
  end
end
