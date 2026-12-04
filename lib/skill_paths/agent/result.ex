defmodule SkillPaths.Agent.Result do
  @moduledoc """
  What an agent feature produced and *how*: written by an LLM, or by the
  offline fallback, plus the attempts that led there. The UI uses it to show
  a badge such as "Groq · after Gemini timed out" or "Offline: no AI key".
  """

  alias SkillPaths.LLM

  @enforce_keys [:value, :source]
  defstruct [:value, :source, :provider, :model, attempts: []]

  @type t(value) :: %__MODULE__{
          value: value,
          source: :llm | :offline,
          provider: String.t() | nil,
          model: String.t() | nil,
          attempts: [SkillPaths.LLM.Router.attempt()]
        }

  def from_llm(value, %{label: label, model: model, attempts: attempts}),
    do: %__MODULE__{value: value, source: :llm, provider: label, model: model, attempts: attempts}

  def offline(value, attempts), do: %__MODULE__{value: value, source: :offline, attempts: attempts}

  @doc "One line explaining where the result came from."
  @spec explain(t(term())) :: String.t()
  def explain(%__MODULE__{source: :llm, provider: provider, attempts: [_only]}), do: "Written by #{provider}"

  def explain(%__MODULE__{source: :llm, provider: provider, attempts: attempts}),
    do: "Written by #{provider} after fallback: #{LLM.describe_attempts(attempts)}"

  def explain(%__MODULE__{source: :offline, attempts: []}),
    do: "Offline result: no AI provider is configured (add a free key in .env)"

  def explain(%__MODULE__{source: :offline, attempts: attempts}),
    do: "Offline result, because every AI provider failed: #{LLM.describe_attempts(attempts)}"
end
