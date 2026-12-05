import Config

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Course lookups (oEmbed, link checks, YouTube search) never reach the
# network in tests: they go to Req.Test stubs.
config :skill_paths, SkillPaths.Courses, req_options: [plug: {Req.Test, SkillPaths.Courses}]

# GitHub imports never reach the network in tests either.
config :skill_paths, SkillPaths.GitHub, req_options: [plug: {Req.Test, SkillPaths.GitHub}]

# Job APIs never reach the network in tests.
config :skill_paths, SkillPaths.Jobs, req_options: [plug: {Req.Test, SkillPaths.Jobs}]

# No real LLM providers in tests: each test passes its own (see LLM.TestAdapter).
config :skill_paths, SkillPaths.LLM, providers: [], timeout_ms: 300, allow_simulation: true

# Cheap PIN hashing in tests (production uses 600,000 PBKDF2 iterations).
config :skill_paths, SkillPaths.Profiles.Pin, iterations: 1_000

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :skill_paths, SkillPaths.Repo,
  database: Path.expand("../skill_paths_test.db", __DIR__),
  pool_size: 5,
  pool: Ecto.Adapters.SQL.Sandbox

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :skill_paths, SkillPathsWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "C0BuuCcnPvJkPanI0RkNvFupTT2ipzurL1XKIR61ymJF1c20M8VSEKyYwANrEv/6",
  server: false
