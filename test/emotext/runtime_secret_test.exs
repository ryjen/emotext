defmodule Emotext.RuntimeSecretTest do
  use ExUnit.Case, async: false

  alias Emotext.RuntimeSecret

  @env_key "SECRET_KEY_BASE"
  @file_env_key "SECRET_KEY_BASE_FILE"
  @managed_env [
    @env_key,
    @file_env_key,
    "DATABASE_URL",
    "DATABASE_URL_FILE",
    "SQLITE_DATABASE_PATH",
    "GUARDIAN_SECRET_KEY",
    "GUARDIAN_SECRET_KEY_FILE"
  ]

  setup do
    original = Map.new(@managed_env, &{&1, System.get_env(&1)})
    Enum.each(@managed_env, &System.delete_env/1)

    on_exit(fn ->
      Enum.each(original, fn
        {key, nil} -> System.delete_env(key)
        {key, value} -> System.put_env(key, value)
      end)
    end)

    :ok
  end

  test "uses the direct environment value when no file is configured" do
    System.put_env(@env_key, "environment-secret")
    assert RuntimeSecret.fetch!(@env_key, @file_env_key) == "environment-secret"
  end

  test "file value takes precedence over the environment value" do
    path = write_secret!("file-secret\n")
    System.put_env(@env_key, "environment-secret")
    System.put_env(@file_env_key, path)
    assert RuntimeSecret.fetch!(@env_key, @file_env_key) == "file-secret"
  end

  test "production runtime config consumes the file-backed secret" do
    path = write_secret!("runtime-file-secret\n")
    System.put_env(@file_env_key, path)
    System.put_env("SQLITE_DATABASE_PATH", "/tmp/emotext-test.sqlite3")
    System.put_env("DATABASE_URL", "ecto://postgres:postgres@localhost/emotext_test")
    System.put_env("GUARDIAN_SECRET_KEY", "guardian-secret")

    config = Config.Reader.read!("config/runtime.exs", env: :prod)

    endpoint_config =
      config
      |> Keyword.fetch!(:emotext)
      |> Keyword.fetch!(Emotext.Web.Endpoint)

    assert endpoint_config[:secret_key_base] == "runtime-file-secret"
  end

  test "production database and Guardian files take precedence and fail closed" do
    System.put_env(@env_key, "environment-secret")
    System.put_env("SQLITE_DATABASE_PATH", "/tmp/emotext-test.sqlite3")
    System.put_env("DATABASE_URL", "ecto://localhost/unused")
    System.put_env("GUARDIAN_SECRET_KEY", "unused")
    System.put_env("DATABASE_URL_FILE", write_secret!("ecto://localhost/emotext_test\n"))
    System.put_env("GUARDIAN_SECRET_KEY_FILE", write_secret!("guardian-file-secret\n"))

    config = Config.Reader.read!("config/runtime.exs", env: :prod)
    assert config[:emotext][Emotext.Guardian][:secret_key] == "guardian-file-secret"

    keys =
      case Emotext.Repo.__adapter__() do
        Ecto.Adapters.Postgres ->
          assert config[:emotext][Emotext.Repo][:url] == "ecto://localhost/emotext_test"
          ~w(DATABASE_URL_FILE GUARDIAN_SECRET_KEY_FILE)

        Ecto.Adapters.SQLite3 ->
          System.put_env("DATABASE_URL_FILE", "")
          sqlite = Config.Reader.read!("config/runtime.exs", env: :prod)
          assert sqlite[:emotext][Emotext.Repo][:database] == "/tmp/emotext-test.sqlite3"
          ~w(GUARDIAN_SECRET_KEY_FILE)
      end

    for key <- keys do
      path = System.fetch_env!(key)
      System.put_env(key, write_secret!("\n"))

      assert_raise RuntimeError, "#{key} points to an empty secret file", fn ->
        Config.Reader.read!("config/runtime.exs", env: :prod)
      end

      System.put_env(key, path)
    end
  end

  test "file secret preserves leading whitespace while trimming trailing whitespace" do
    path = write_secret!("  leading-secret  \n")
    System.put_env(@file_env_key, path)

    assert RuntimeSecret.fetch!(@env_key, @file_env_key) == "  leading-secret"
  end

  test "configured unreadable file fails closed instead of falling back" do
    System.put_env(@env_key, "environment-secret")

    System.put_env(
      @file_env_key,
      Path.join(System.tmp_dir!(), "missing-#{System.unique_integer([:positive])}")
    )

    assert_raise RuntimeError, ~r/SECRET_KEY_BASE_FILE/, fn ->
      RuntimeSecret.fetch!(@env_key, @file_env_key)
    end
  end

  test "empty file is rejected" do
    path = write_secret!("\n")
    System.put_env(@file_env_key, path)

    assert_raise RuntimeError, ~r/empty secret file/, fn ->
      RuntimeSecret.fetch!(@env_key, @file_env_key)
    end
  end

  test "oversized file is rejected" do
    path = write_secret!(String.duplicate("x", 64 * 1024 + 1))
    System.put_env(@file_env_key, path)

    assert_raise RuntimeError, ~r/exceeds 65536 bytes/, fn ->
      RuntimeSecret.fetch!(@env_key, @file_env_key)
    end
  end

  defp write_secret!(contents) do
    path = Path.join(System.tmp_dir!(), "emotext-secret-#{System.unique_integer([:positive])}")
    File.write!(path, contents, [:binary])
    on_exit(fn -> File.rm(path) end)
    path
  end
end
