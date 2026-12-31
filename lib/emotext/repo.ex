defmodule Emotext.Repo do
  use Ecto.Repo,
    otp_app: :emotext,
    adapter: Application.compile_env!(:emotext, :repo_adapter)
end
