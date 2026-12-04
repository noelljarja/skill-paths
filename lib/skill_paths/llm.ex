defmodule SkillPaths.LLM do
  @moduledoc """
  Entry point to the LLM layer.

  Providers come from config (`config/runtime.exs`). Only those with a key
  (or, for Ollama, a URL) are *enabled*. `ask_json/4` sends one request
  through `SkillPaths.LLM.Router`, which handles timeouts, fallbacks and the
  circuit breaker. Callers always get either a validated value or the list
  of failed attempts, never an exception, so they can fall back to offline
  logic.
  """

  alias SkillPaths.LLM.Health
  alias SkillPaths.LLM.JSONOutput
  alias SkillPaths.LLM.ProviderConfig
  alias SkillPaths.LLM.Router

  @doc "Every configured provider, enabled or not."
  @spec providers() :: [ProviderConfig.t()]
  def providers do
    :skill_paths |> Application.get_env(__MODULE__, []) |> Keyword.get(:providers, []) |> Enum.map(&ProviderConfig.new/1)
  end

  @doc "Providers that can be called (they have a key or URL)."
  @spec enabled_providers() :: [ProviderConfig.t()]
  def enabled_providers, do: Enum.filter(providers(), &ProviderConfig.configured?/1)

  @doc "True when at least one provider is enabled."
  @spec available?() :: boolean()
  def available?, do: enabled_providers() != []

  @spec timeout_ms() :: pos_integer()
  def timeout_ms, do: config(:timeout_ms, 20_000)

  @doc "Whether the UI may switch on simulated failures (on in dev, off in prod by default)."
  @spec simulation_allowed?() :: boolean()
  def simulation_allowed?, do: config(:allow_simulation, false)

  defp config(key, default), do: :skill_paths |> Application.get_env(__MODULE__, []) |> Keyword.get(key, default)

  @doc """
  Sends a system + user prompt and expects a JSON object back.

  `validate` receives the decoded map and returns `{:ok, value}` or
  `{:error, reason}`; a rejected answer makes the router try the next
  provider. Remaining options go to `Router.run/2` (`:prefer`, `:providers`…).
  """
  @spec ask_json(String.t(), String.t(), (map() -> {:ok, term()} | {:error, term()}), keyword()) ::
          {:ok, term(), Router.meta()} | {:error, [Router.attempt()]}
  def ask_json(system, user, validate, opts \\ []) do
    messages = [%{role: :system, content: system}, %{role: :user, content: user}]

    parse = fn text ->
      with {:ok, object} <- JSONOutput.decode(text), do: validate.(object)
    end

    opts = opts |> Keyword.put(:parse, parse) |> Keyword.put_new_lazy(:providers, &enabled_providers/0)
    Router.run(messages, opts)
  end

  @check_system ~s(Reply with exactly this JSON object and nothing else: {"ok": true})

  @doc """
  Checks which configured keys actually work: sends every enabled provider
  a tiny request in the background (bypassing the circuit breaker). Results
  land in `Health`, which broadcasts them, so open pages update as each
  answer arrives. Returns how many providers are being checked, or with
  `await: true` the `{name, :ok | {:error, attempts}}` results.
  """
  @spec check_providers(keyword()) :: non_neg_integer() | [{atom(), :ok | {:error, list()}}]
  def check_providers(opts \\ []) do
    {await?, opts} = Keyword.pop(opts, :await, false)
    providers = Keyword.get_lazy(opts, :providers, &enabled_providers/0)
    supervisor = Keyword.get(opts, :task_supervisor, SkillPaths.LLM.TaskSupervisor)

    if await? do
      providers
      |> Enum.map(&Task.Supervisor.async_nolink(supervisor, fn -> {&1.name, check(&1, opts)} end))
      |> Task.await_many(:infinity)
    else
      # Fire and forget: no reply messages to the caller (a LiveView would
      # have to handle them); results reach the UI through Health's broadcast.
      Enum.each(providers, &Task.Supervisor.start_child(supervisor, fn -> check(&1, opts) end))
      length(providers)
    end
  end

  defp check(provider, opts) do
    validate = fn object -> {:ok, object} end

    case ask_json(@check_system, "ping", validate, Keyword.merge(opts, providers: [provider], force: true)) do
      {:ok, _object, _meta} -> :ok
      {:error, attempts} -> {:error, attempts}
    end
  end

  @doc """
  Per-provider status for the UI: `:disabled` (no key), `:ok`, or
  `:cooling_down`, plus tier, whether the last call worked, and the active
  failure simulation.
  """
  @spec statuses() :: [map()]
  def statuses do
    health = Health.status()
    blank = %{state: :ok, cooldown_ms: 0, last_error: nil, working: nil, simulate: nil}

    for provider <- providers() do
      entry = Map.merge(blank, Map.get(health, provider.name, %{}))

      %{
        name: provider.name,
        label: provider.label,
        model: provider.model,
        tier: provider.tier,
        state: if(ProviderConfig.configured?(provider), do: entry.state, else: :disabled),
        cooldown_ms: entry.cooldown_ms,
        working: entry.working,
        last_error: entry.last_error && describe_error(entry.last_error),
        simulate: entry.simulate
      }
    end
  end

  @doc "Plain-language reason for a failed attempt, shown to the learner."
  @spec describe_error(term()) :: String.t()
  def describe_error(:timeout), do: "timed out"
  def describe_error(:unauthorized), do: "rejected the API key"
  def describe_error(:empty_response), do: "returned an empty answer"
  def describe_error(:run_failed), do: "reported a failed run"
  def describe_error({:rate_limited, nil}), do: "rate limited"
  def describe_error({:rate_limited, seconds}), do: "rate limited (retry in #{seconds}s)"
  def describe_error({:http_error, status}), do: "returned HTTP #{status}"
  def describe_error({:transport, reason}), do: "unreachable (#{inspect(reason)})"
  def describe_error({:invalid_output, why}), do: "gave an unusable answer (#{why})"
  def describe_error({:crashed, _}), do: "crashed"
  def describe_error({:skipped, :cooling_down}), do: "skipped while cooling down"
  def describe_error({:error, reason}), do: describe_error(reason)
  def describe_error(other), do: inspect(other)

  @doc "One-line trace of attempts: \"Google Gemini timed out → Groq ✓\"."
  @spec describe_attempts([Router.attempt()]) :: String.t()
  def describe_attempts(attempts) do
    Enum.map_join(attempts, " → ", fn
      %{label: label, outcome: :ok} -> "#{label} ✓"
      %{label: label, outcome: outcome} -> "#{label} #{describe_error(outcome)}"
    end)
  end
end
