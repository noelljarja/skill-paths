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

  @doc """
  Per-provider status for the UI: `:disabled` (no key), `:ok`, or
  `:cooling_down`, plus the active failure simulation.
  """
  @spec statuses() :: [map()]
  def statuses do
    health = Health.status()

    for provider <- providers() do
      entry = Map.get(health, provider.name, %{state: :ok, cooldown_ms: 0, last_error: nil, simulate: nil})

      %{
        name: provider.name,
        label: provider.label,
        model: provider.model,
        state: if(ProviderConfig.configured?(provider), do: entry.state, else: :disabled),
        cooldown_ms: entry.cooldown_ms,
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
