defmodule SkillPaths.LLM.ProviderConfig do
  @moduledoc """
  One configured LLM provider. Built from `config :skill_paths, SkillPaths.LLM`.

  `Inspect` leaves out `api_key`, so a key never ends up in logs, crash
  reports or the LiveView debugger.
  """

  @derive {Inspect, except: [:api_key]}
  @enforce_keys [:name, :label, :adapter, :model]
  defstruct [
    :name,
    :label,
    :adapter,
    :base_url,
    :model,
    :api_key,
    :temperature,
    tier: :free,
    keyless: false,
    req_options: []
  ]

  @typedoc """
  `tier` is `:free` (usable on a free tier) or `:paid` (needs credits); free
  providers are tried before paid ones. `temperature` is omitted from the
  request when `nil`: newer reasoning models reject non-default values.
  """
  @type t :: %__MODULE__{
          name: atom(),
          label: String.t(),
          adapter: module(),
          base_url: String.t() | nil,
          model: String.t(),
          api_key: String.t() | nil,
          temperature: float() | nil,
          tier: :free | :paid,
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
