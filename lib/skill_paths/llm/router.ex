defmodule SkillPaths.LLM.Router do
  @moduledoc """
  Runs one LLM request across providers until one gives a valid answer.

  For each provider, in order (the learner's choice first):

    1. skip it if its circuit is open (`SkillPaths.LLM.Health`);
    2. call it in a supervised, unlinked task with a hard timeout, so a hung
       or crashing HTTP call can never take the caller (a LiveView) down;
    3. validate the text with the caller's `:parse` function: bad JSON or
       unknown skill ids count as a failure, just like an HTTP error;
    4. record the outcome, then return or move on to the next provider.

  The result always carries the list of attempts, so the UI can explain
  *why* it fell back ("Gemini timed out → Groq rate limited → offline").
  """
  alias SkillPaths.LLM.Health
  alias SkillPaths.LLM.ProviderConfig

  require Logger

  @type attempt :: %{
          provider: atom(),
          label: String.t(),
          outcome: :ok | {:error, term()} | {:skipped, :cooling_down},
          ms: non_neg_integer()
        }
  @type meta :: %{provider: atom(), label: String.t(), model: String.t(), attempts: [attempt()]}

  @doc """
  Options:

    * `:parse` (required): `(String.t() -> {:ok, value} | {:error, reason})`
    * `:providers`: the candidate `ProviderConfig`s, in default order
    * `:prefer`: provider name to try first
    * `:timeout_ms`: per-provider limit
    * `:json`: ask providers for JSON output (default `true`)
    * `:force`: call even if the circuit is open (used by the explicit key check)
    * `:health`, `:task_supervisor`, `:allow_simulation`: injectable for tests
  """
  @spec run([SkillPaths.LLM.Provider.message()], keyword()) :: {:ok, term(), meta()} | {:error, [attempt()]}
  def run(messages, opts) do
    parse = Keyword.fetch!(opts, :parse)

    opts
    |> Keyword.fetch!(:providers)
    |> prefer(opts[:prefer])
    |> Enum.reduce_while([], fn provider, attempts ->
      case attempt(provider, messages, parse, opts) do
        {:ok, value, attempt} ->
          {:halt, {:ok, value, provider, Enum.reverse([attempt | attempts])}}

        {:error, attempt} ->
          {:cont, [attempt | attempts]}
      end
    end)
    |> case do
      {:ok, value, provider, attempts} ->
        {:ok, value, %{provider: provider.name, label: provider.label, model: provider.model, attempts: attempts}}

      attempts ->
        {:error, Enum.reverse(attempts)}
    end
  end

  defp prefer(providers, nil), do: providers

  defp prefer(providers, name) do
    {first, rest} = Enum.split_with(providers, &(&1.name == name))
    first ++ rest
  end

  defp attempt(%ProviderConfig{} = provider, messages, parse, opts) do
    health = Keyword.get(opts, :health, Health)

    case if(opts[:force], do: :ok, else: Health.check(health, provider.name)) do
      {:cooling_down, _ms} ->
        {:error, attempt_entry(provider, {:skipped, :cooling_down}, 0)}

      :ok ->
        started = System.monotonic_time(:millisecond)
        result = provider |> call(messages, opts) |> validate(parse)
        ms = System.monotonic_time(:millisecond) - started

        :ok = Health.record(health, provider.name, if(match?({:ok, _}, result), do: :ok, else: result))

        :telemetry.execute([:skill_paths, :llm, :call], %{duration_ms: ms}, %{
          provider: provider.name,
          ok: match?({:ok, _}, result)
        })

        case result do
          {:ok, value} ->
            {:ok, value, attempt_entry(provider, :ok, ms)}

          {:error, reason} = error ->
            Logger.warning("LLM provider #{provider.name} failed: #{SkillPaths.LLM.describe_error(reason)}")
            {:error, attempt_entry(provider, error, ms)}
        end
    end
  end

  defp attempt_entry(provider, outcome, ms),
    do: %{provider: provider.name, label: provider.label, outcome: outcome, ms: ms}

  defp call(provider, messages, opts) do
    supervisor = Keyword.get(opts, :task_supervisor, SkillPaths.LLM.TaskSupervisor)
    timeout = Keyword.get(opts, :timeout_ms, SkillPaths.LLM.timeout_ms())
    simulation = simulation(provider, opts)
    chat_opts = [json: Keyword.get(opts, :json, true)]

    task = Task.Supervisor.async_nolink(supervisor, fn -> invoke(provider, messages, chat_opts, simulation) end)

    case Task.yield(task, timeout) || Task.shutdown(task, :brutal_kill) do
      {:ok, result} -> result
      {:exit, reason} -> {:error, {:crashed, Exception.format_exit(reason)}}
      nil -> {:error, :timeout}
    end
  end

  defp simulation(provider, opts) do
    if Keyword.get(opts, :allow_simulation, SkillPaths.LLM.simulation_allowed?()),
      do: Health.simulation(Keyword.get(opts, :health, Health), provider.name)
  end

  defp invoke(provider, messages, chat_opts, nil), do: provider.adapter.chat(provider, messages, chat_opts)
  defp invoke(_provider, _messages, _opts, :timeout), do: Process.sleep(:infinity)
  defp invoke(_provider, _messages, _opts, :rate_limit), do: {:error, {:rate_limited, 30}}
  defp invoke(_provider, _messages, _opts, :server_error), do: {:error, {:http_error, 503}}
  defp invoke(_provider, _messages, _opts, :bad_output), do: {:ok, "Sure! Here is your plan: step one, learn things."}

  defp validate({:ok, text}, parse) do
    case parse.(text) do
      {:ok, value} -> {:ok, value}
      {:error, reason} -> {:error, normalise_parse_error(reason)}
    end
  end

  defp validate(error, _parse), do: error

  defp normalise_parse_error({:invalid_output, _} = reason), do: reason
  defp normalise_parse_error(reason) when is_binary(reason), do: {:invalid_output, reason}
  defp normalise_parse_error(reason), do: {:invalid_output, inspect(reason)}
end
