if Emotext.Repo.__adapter__() == Ecto.Adapters.SQLite3 do
  defmodule Emotext.SQLiteTest do
    use Emotext.ModelCase, async: false

    test "enforces foreign keys and retains the newest 500 messages even on tied timestamps" do
      assert %{rows: [[1]]} = Repo.query!("PRAGMA foreign_keys")
      assert %{rows: [["wal"]]} = Repo.query!("PRAGMA journal_mode")
      now = DateTime.utc_now(:second)

      for n <- 1..502 do
        Repo.insert!(%Emotext.History{message: to_string(n), inserted_at: now})
      end

      messages = Repo.all(from h in Emotext.History, select: h.message)
      assert length(messages) == 500
      assert MapSet.new(messages) == MapSet.new(3..502, &to_string/1)
    end
  end
end
