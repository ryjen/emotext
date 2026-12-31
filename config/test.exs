import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
if System.get_env("EMOTEXT_DB") == "sqlite" do
  config :emotext, Emotext.Repo,
    database: Path.expand("../db/test#{System.get_env("MIX_TEST_PARTITION")}.sqlite3", __DIR__),
    pool: Ecto.Adapters.SQL.Sandbox,
    pool_size: 1
else
  config :emotext, Emotext.Repo,
    username: "postgres",
    password: "postgres",
    hostname: "localhost",
    database: "emotext_test#{System.get_env("MIX_TEST_PARTITION")}",
    pool: Ecto.Adapters.SQL.Sandbox,
    pool_size: System.schedulers_online() * 2
end

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :emotext, Emotext.Web.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "s69tpapgoOQvslbnbbz27qUH8t+6R10GFONQMQXg7kHNoI1zv69JCRCwFctbnuN8",
  server: false

# In test we don't send emails.
config :emotext, Emotext.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters.
config :swoosh, :api_client, false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

config :emotext, Emotext.Guardian, secret_key: "test-only-not-for-production"
