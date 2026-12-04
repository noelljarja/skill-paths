defmodule SkillPaths.LLM.Settings do
  @moduledoc """
  The learner's preferred provider (tried first, others follow as fallbacks).

  This is a single-user, locally run app, so the preference is app-wide and
  lives in a small Agent. Changes are broadcast on `SkillPaths.LLM.Health.topic/0`
  so every open page shows the same choice.
  """
  use Agent

  alias SkillPaths.LLM
  alias SkillPaths.LLM.Health

  def start_link(_opts), do: Agent.start_link(fn -> nil end, name: __MODULE__)

  @doc "The preferred provider if it's still enabled, otherwise the first enabled one."
  @spec preferred() :: atom() | nil
  def preferred do
    enabled = Enum.map(LLM.enabled_providers(), & &1.name)
    choice = Agent.get(__MODULE__, & &1)
    if choice in enabled, do: choice, else: List.first(enabled)
  end

  @doc "Sets the preferred provider. Unknown or disabled names are rejected."
  @spec prefer(atom()) :: :ok | {:error, :unknown_provider}
  def prefer(name) do
    if Enum.any?(LLM.enabled_providers(), &(&1.name == name)) do
      Agent.update(__MODULE__, fn _ -> name end)
      Phoenix.PubSub.broadcast(SkillPaths.PubSub, Health.topic(), {:llm_preferred, name})
    else
      {:error, :unknown_provider}
    end
  end
end
