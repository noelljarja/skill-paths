defmodule SkillPaths.LLM.TestAdapter do
  @moduledoc """
  Provider adapter for tests: replies with whatever the `:respond` function in
  the provider's `req_options` returns.
  """
  @behaviour SkillPaths.LLM.Provider

  alias SkillPaths.LLM.ProviderConfig

  @impl true
  def chat(%ProviderConfig{req_options: opts}, messages, _chat_opts), do: Keyword.fetch!(opts, :respond).(messages)

  @doc "A provider named `name` that answers with `respond.(messages)`."
  def provider(name, respond) do
    ProviderConfig.new(
      name: name,
      label: name |> to_string() |> String.capitalize(),
      adapter: __MODULE__,
      model: "test-model",
      base_url: "http://test",
      api_key: "test-key",
      req_options: [respond: respond]
    )
  end
end
