defmodule SkillPaths.LLM.HealthTest do
  use ExUnit.Case, async: true

  alias SkillPaths.LLM.Health

  setup do
    clock = start_supervised!({Agent, fn -> 0 end})
    now = fn -> Agent.get(clock, & &1) end
    health = start_supervised!({Health, name: nil, broadcast: false, clock: now})
    %{health: health, advance: fn ms -> Agent.update(clock, &(&1 + ms)) end}
  end

  test "a provider starts available", %{health: health} do
    assert Health.check(health, :gemini) == :ok
  end

  test "rate limits open the circuit for retry-after seconds", %{health: health, advance: advance} do
    Health.record(health, :groq, {:error, {:rate_limited, 30}})
    assert {:cooling_down, 30_000} = Health.check(health, :groq)

    advance.(30_000)
    assert Health.check(health, :groq) == :ok
  end

  test "a bad key rests the provider for ten minutes", %{health: health} do
    Health.record(health, :xai, {:error, :unauthorized})
    assert {:cooling_down, 600_000} = Health.check(health, :xai)
  end

  test "three failures in a row open the circuit; a success closes it", %{health: health} do
    for _ <- 1..2, do: Health.record(health, :gemini, {:error, :timeout})
    assert Health.check(health, :gemini) == :ok

    Health.record(health, :gemini, {:error, :timeout})
    assert {:cooling_down, _} = Health.check(health, :gemini)

    Health.record(health, :gemini, :ok)
    assert Health.check(health, :gemini) == :ok
    assert %{gemini: %{failures: 0, state: :ok}} = Health.status(health)
  end

  test "simulations can be switched on and off", %{health: health} do
    :ok = Health.simulate(health, :gemini, :timeout)
    assert Health.simulation(health, :gemini) == :timeout
    assert %{gemini: %{simulate: :timeout}} = Health.status(health)

    :ok = Health.simulate(health, :gemini, nil)
    assert Health.simulation(health, :gemini) == nil
  end
end
