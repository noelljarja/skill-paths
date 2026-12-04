defmodule SkillPaths.LLM.Health do
  @moduledoc """
  Per-provider circuit breaker, so a failing provider is rested instead of
  being retried on every request.

    * a 429 opens the circuit for the provider's `retry-after` (capped);
    * an auth failure opens it for 10 minutes (a bad key won't fix itself);
    * three consecutive other failures open it for a minute;
    * any success closes it again.

  `working` remembers the last outcome (`true`, `false`, or `nil` before the
  first call), so the UI can say which keys are verified to work.

  It also holds the failure *simulation* switches used to demo fallbacks
  (`simulate/3`), and broadcasts every change on `"llm:health"` so the UI
  status badges update live.
  """
  use GenServer

  @failure_threshold 3
  @cooldown_ms to_timeout(minute: 1)
  @auth_cooldown_ms to_timeout(minute: 10)
  @max_rate_limit_ms to_timeout(minute: 5)
  @default_rate_limit_ms to_timeout(second: 30)
  @topic "llm:health"

  @type simulation :: :timeout | :rate_limit | :bad_output | :server_error
  @type provider_status :: %{
          state: :ok | :cooling_down,
          cooldown_ms: non_neg_integer(),
          failures: non_neg_integer(),
          last_error: term() | nil,
          working: boolean() | nil,
          simulate: simulation() | nil
        }

  def simulations, do: [:timeout, :rate_limit, :bad_output, :server_error]
  def topic, do: @topic

  # --- Client ---------------------------------------------------------------

  @doc "Starts the breaker. Pass `name: nil` for an unnamed instance (tests)."
  def start_link(opts) do
    {name, opts} = Keyword.pop(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, opts, if(name, do: [name: name], else: []))
  end

  @doc "`:ok` if the provider may be called now, or `{:cooling_down, ms_left}`."
  @spec check(GenServer.server(), atom()) :: :ok | {:cooling_down, pos_integer()}
  def check(server \\ __MODULE__, provider), do: GenServer.call(server, {:check, provider})

  @doc "Records the outcome of a call: `:ok` or `{:error, reason}`."
  @spec record(GenServer.server(), atom(), :ok | {:error, term()}) :: :ok
  def record(server \\ __MODULE__, provider, outcome), do: GenServer.call(server, {:record, provider, outcome})

  @doc "Status of every provider seen so far, keyed by name."
  @spec status(GenServer.server()) :: %{atom() => provider_status()}
  def status(server \\ __MODULE__), do: GenServer.call(server, :status)

  @doc "Makes the next calls to `provider` fail in the given way (`nil` turns it off)."
  @spec simulate(GenServer.server(), atom(), simulation() | nil) :: :ok
  def simulate(server \\ __MODULE__, provider, mode)
      when mode in [nil, :timeout, :rate_limit, :bad_output, :server_error],
      do: GenServer.call(server, {:simulate, provider, mode})

  @doc "The active simulation for a provider, if any."
  @spec simulation(GenServer.server(), atom()) :: simulation() | nil
  def simulation(server \\ __MODULE__, provider), do: GenServer.call(server, {:simulation, provider})

  @doc "Closes every circuit and clears simulations."
  def reset(server \\ __MODULE__), do: GenServer.call(server, :reset)

  # --- Server ---------------------------------------------------------------

  @impl true
  def init(opts) do
    clock = Keyword.get(opts, :clock, fn -> System.monotonic_time(:millisecond) end)
    {:ok, %{providers: %{}, simulate: %{}, clock: clock, broadcast?: Keyword.get(opts, :broadcast, true)}}
  end

  @impl true
  def handle_call({:check, provider}, _from, state) do
    reply =
      case cooldown_left(state, provider) do
        0 -> :ok
        ms -> {:cooling_down, ms}
      end

    {:reply, reply, state}
  end

  def handle_call({:record, provider, outcome}, _from, state) do
    entry = Map.get(state.providers, provider, blank())
    state = put_in(state, [:providers, provider], apply_outcome(entry, outcome, state.clock.()))
    {:reply, :ok, broadcast(state)}
  end

  def handle_call(:status, _from, state), do: {:reply, build_status(state), state}

  def handle_call({:simulate, provider, nil}, _from, state),
    do: {:reply, :ok, broadcast(%{state | simulate: Map.delete(state.simulate, provider)})}

  def handle_call({:simulate, provider, mode}, _from, state),
    do: {:reply, :ok, broadcast(%{state | simulate: Map.put(state.simulate, provider, mode)})}

  def handle_call({:simulation, provider}, _from, state), do: {:reply, Map.get(state.simulate, provider), state}

  def handle_call(:reset, _from, state), do: {:reply, :ok, broadcast(%{state | providers: %{}, simulate: %{}})}

  defp blank, do: %{failures: 0, open_until: nil, last_error: nil, working: nil}

  defp apply_outcome(_entry, :ok, _now), do: %{blank() | working: true}

  defp apply_outcome(entry, {:error, reason}, now) do
    failures = entry.failures + 1

    open_ms =
      case reason do
        {:rate_limited, seconds} when is_integer(seconds) -> min(to_timeout(second: seconds), @max_rate_limit_ms)
        {:rate_limited, _} -> @default_rate_limit_ms
        :unauthorized -> @auth_cooldown_ms
        _ when failures >= @failure_threshold -> @cooldown_ms
        _ -> nil
      end

    %{entry | failures: failures, last_error: reason, open_until: open_ms && now + open_ms, working: false}
  end

  defp cooldown_left(state, provider) do
    case state.providers[provider] do
      %{open_until: until} when is_integer(until) -> max(until - state.clock.(), 0)
      _ -> 0
    end
  end

  defp build_status(state) do
    names = Enum.uniq(Map.keys(state.providers) ++ Map.keys(state.simulate))

    Map.new(names, fn name ->
      entry = Map.get(state.providers, name, blank())
      left = cooldown_left(state, name)

      {name,
       %{
         state: if(left > 0, do: :cooling_down, else: :ok),
         cooldown_ms: left,
         failures: entry.failures,
         last_error: entry.last_error,
         working: entry.working,
         simulate: Map.get(state.simulate, name)
       }}
    end)
  end

  defp broadcast(%{broadcast?: false} = state), do: state

  defp broadcast(state) do
    Phoenix.PubSub.broadcast(SkillPaths.PubSub, @topic, {:llm_health, build_status(state)})
    state
  end
end
