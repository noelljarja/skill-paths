defmodule SkillPaths.Jobs.Cache do
  @moduledoc """
  Keeps job API answers for 6 hours, so every learner shares one request per
  source and search, and the sources' limits are respected (Remotive: at
  most 4 calls a day; Jobicy: one pass an hour).

  The table is public and owned by this process; lookups and fetches run in
  the caller (so tests' `Req.Test` stubs apply). If a refresh fails, the
  stale answer is kept and retried after 15 minutes; a failure with nothing
  cached is remembered for a minute so a broken source isn't hammered.
  """
  use GenServer

  @table __MODULE__
  @ttl to_timeout(hour: 6)
  @retry_stale to_timeout(minute: 15)
  @retry_error to_timeout(minute: 1)

  def start_link(_opts), do: GenServer.start_link(__MODULE__, nil, name: __MODULE__)

  @impl true
  def init(nil), do: {:ok, :ets.new(@table, [:named_table, :public, :set, read_concurrency: true])}

  @doc "The cached value for `key`, or `fun`'s `{:ok, value}` when missing or stale."
  @spec fetch(term(), (-> {:ok, term()} | {:error, term()})) :: {:ok, term()} | {:error, term()}
  def fetch(key, fun) do
    now = System.monotonic_time(:millisecond)

    if :ets.whereis(@table) == :undefined do
      # The cache isn't running (e.g. a dev server started before it existed):
      # answer uncached rather than fail.
      fun.()
    else
      case :ets.lookup(@table, key) do
        [{^key, result, fresh_until}] when now < fresh_until -> result
        cached -> refresh(key, fun, cached, now)
      end
    end
  end

  defp refresh(key, fun, cached, now) do
    case fun.() do
      {:ok, _value} = ok ->
        put(key, ok, now + @ttl)

      {:error, _reason} = error ->
        case cached do
          [{^key, {:ok, _value} = stale, _until}] -> put(key, stale, now + @retry_stale)
          _nothing_usable -> put(key, error, now + @retry_error)
        end
    end
  end

  defp put(key, result, fresh_until) do
    :ets.insert(@table, {key, result, fresh_until})
    result
  end

  @doc "Forgets everything (tests)."
  def clear, do: :ets.delete_all_objects(@table)
end
