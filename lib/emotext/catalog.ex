defmodule Emotext.Catalog do
  @moduledoc "Install the original built-in commands on an empty deployment."
  import Ecto.Query
  alias Emotext.{Action, Alias, Repo}

  def install! do
    {:ok, counts} =
      Repo.transaction(fn ->
        actions = from(a in Action, where: is_nil(a.user_id))
        aliases = from(a in Alias, where: is_nil(a.user_id))

        unless Repo.exists?(actions) or Repo.exists?(aliases) do
          Code.eval_file(Application.app_dir(:emotext, "priv/repo/seeds.exs"))
        end

        {Repo.aggregate(actions, :count), Repo.aggregate(aliases, :count)}
      end)

    counts
  end
end
