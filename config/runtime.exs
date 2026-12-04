import Config

alias SkillPaths.LLM.OpenAICompatible

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/skill_paths start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :skill_paths, SkillPathsWeb.Endpoint, server: true
end

config :skill_paths, SkillPathsWeb.Endpoint, http: [port: String.to_integer(System.get_env("PORT", "4000"))]

# In development, read LLM keys from a git-ignored `.env` file so nothing has
# to be exported by hand. Variables already set in the shell win.
if config_env() == :dev and File.exists?(".env") do
  ".env"
  |> File.read!()
  |> String.split(~r/\R/)
  |> Enum.map(&String.trim/1)
  |> Enum.reject(&(&1 == "" or String.starts_with?(&1, "#")))
  |> Enum.each(fn line ->
    with [key, value] <- String.split(line, "=", parts: 2),
         key = String.trim(key),
         nil <- System.get_env(key) do
      System.put_env(key, value |> String.trim() |> String.trim("\""))
    end
  end)
end

# ## LLM providers (all usable on a free tier)
#
# A provider is enabled when its key is set (Ollama: when OLLAMA_URL is set).
# Keys are only ever read here, from the environment: never stored or logged.
# Model ids change often on free tiers, so each one can be overridden.
if config_env() != :test do
  env = fn name, default -> name |> System.get_env() |> then(&if(&1 in [nil, ""], do: default, else: &1)) end

  config :skill_paths, SkillPaths.LLM,
    timeout_ms: String.to_integer(env.("LLM_TIMEOUT_MS", "20000")),
    allow_simulation: env.("LLM_ALLOW_SIMULATION", if(config_env() == :dev, do: "true", else: "false")) == "true",
    providers: [
      %{
        name: :gemini,
        label: "Google Gemini",
        adapter: SkillPaths.LLM.Gemini,
        base_url: "https://generativelanguage.googleapis.com/v1beta",
        model: env.("GEMINI_MODEL", "gemini-flash-latest"),
        api_key: env.("GEMINI_API_KEY", nil)
      },
      %{
        name: :groq,
        label: "Groq",
        adapter: OpenAICompatible,
        base_url: "https://api.groq.com/openai/v1",
        model: env.("GROQ_MODEL", "openai/gpt-oss-120b"),
        api_key: env.("GROQ_API_KEY", nil)
      },
      %{
        name: :openrouter,
        label: "OpenRouter (free models)",
        adapter: OpenAICompatible,
        base_url: "https://openrouter.ai/api/v1",
        model: env.("OPENROUTER_MODEL", "openrouter/free"),
        api_key: env.("OPENROUTER_API_KEY", nil)
      },
      %{
        name: :xai,
        label: "xAI Grok",
        adapter: OpenAICompatible,
        base_url: "https://api.x.ai/v1",
        model: env.("XAI_MODEL", "grok-4.7"),
        api_key: env.("XAI_API_KEY", nil)
      },
      %{
        name: :ollama,
        label: "Ollama (local)",
        adapter: OpenAICompatible,
        base_url: if(url = env.("OLLAMA_URL", nil), do: String.trim_trailing(url, "/") <> "/v1"),
        model: env.("OLLAMA_MODEL", "llama3.2"),
        api_key: nil,
        keyless: true
      }
    ]
end

if config_env() == :dev do
  # Reload browser tabs when matching files change.
  config :skill_paths, SkillPathsWeb.Endpoint,
    live_reload: [
      web_console_logger: true,
      patterns: [
        # Static assets, except user uploads
        ~r"priv/static/(?!uploads/).*\.(js|css|png|jpeg|jpg|gif|svg)$"E,
        # Gettext translations
        ~r"priv/gettext/.*\.po$"E,
        # Router, Controllers, LiveViews and LiveComponents
        ~r"lib/skill_paths_web/router\.ex$"E,
        ~r"lib/skill_paths_web/(controllers|live|components)/.*\.(ex|heex)$"E
      ]
    ]
end

if config_env() == :prod do
  database_path =
    System.get_env("DATABASE_PATH") ||
      raise """
      environment variable DATABASE_PATH is missing.
      For example: /etc/skill_paths/skill_paths.db
      """

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "example.com"

  config :skill_paths, SkillPaths.Repo,
    database: database_path,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "5")

  config :skill_paths, SkillPathsWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://bandit.hexdocs.pm/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0}
    ],
    secret_key_base: secret_key_base

  config :skill_paths, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :skill_paths, SkillPathsWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://plug.hexdocs.pm/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :skill_paths, SkillPathsWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.
end
