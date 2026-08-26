# frozen_string_literal: true

# The dedupe in LedgerEntry.grant! was check-then-insert with only a plain
# index behind it: two concurrent grants for the same act both passed the
# check and both inserted. This makes the index carry the guarantee instead.
class MakeAwardIndexUnique < ActiveRecord::Migration[8.0]
  def change
    remove_index :ledger_entries, name: "index_awards_on_user_kind_and_source"
    add_index :ledger_entries, [ :user_id, :kind, :source_type, :source_id ],
              name: "index_awards_on_user_kind_and_source", unique: true
  end
end
