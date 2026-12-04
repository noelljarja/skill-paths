defmodule SkillPaths.LLM.Provider do
  @moduledoc """
  Behaviour for an LLM provider adapter: send chat messages, get text back.

  Adapters only speak HTTP and normalise errors. Timeouts, fallbacks, circuit
  breaking and output validation live in `SkillPaths.LLM.Router`, so every
  adapter gets the same failure handling for free.
  """

  alias SkillPaths.LLM.ProviderConfig

  @type message :: %{role: :system | :user | :assistant, content: String.t()}

  @typedoc "Normalised failure reasons, shared by all adapters."
  @type error ::
          :timeout
          | :unauthorized
          | :empty_response
          | :run_failed
          | {:rate_limited, retry_after_s :: non_neg_integer() | nil}
          | {:http_error, status :: pos_integer()}
          | {:transport, term()}
          | {:invalid_output, String.t()}
          | {:crashed, String.t()}

  @doc """
  Sends `messages` and returns the model's text. Option `json: true` asks the
  provider for JSON output where it supports that natively.
  """
  @callback chat(ProviderConfig.t(), [message()], keyword()) :: {:ok, String.t()} | {:error, error()}
end
