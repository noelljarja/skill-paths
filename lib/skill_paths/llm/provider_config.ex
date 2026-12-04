defmodule SkillPaths.LLM.ProviderConfig do
  @moduledoc """
  One configured LLM provider. Built from `config :skill_paths, SkillPaths.LLM`.

  `Inspect` leaves out `api_key`, so a key never ends up in logs, crash
  reports or the LiveView debugger.
  """

  @derive {Inspect, except: [:api_key]}
  @enforce_keys [:name, :label, :adapter, :model]
  defstruct [:name, :label, :adapter, :base_url, :model, :api_key, keyless: false, req_options: []]

  @type t :: %__MODULE__{
          name: atom(),
          label: String.t(),
          adapter: module(),
          base_url: String.t() | nil,
          model: String.t(),
          api_key: String.t() | nil,
          keyless: boolean(),
          req_options: keyword()
        }

  @spec new(map() | keyword()) :: t()
  def new(attrs), do: struct!(__MODULE__, attrs)

  @doc "True when the provider has what it needs to be called (a key, or a URL for keyless ones)."
  @spec configured?(t()) :: boolean()
  def configured?(%__MODULE__{keyless: true, base_url: url}), do: is_binary(url) and url != ""
  def configured?(%__MODULE__{api_key: key, base_url: url}), do: is_binary(key) and key != "" and is_binary(url)
end
