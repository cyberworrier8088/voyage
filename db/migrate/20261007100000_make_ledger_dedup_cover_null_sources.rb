# frozen_string_literal: true

# Postgres treats NULLs as distinct in a unique index, so grants with no source
# (onboarding, first project) were never deduplicated by the database.
class MakeLedgerDedupCoverNullSources < ActiveRecord::Migration[8.1]
  def change
    remove_index :ledger_entries, name: "index_awards_on_user_kind_source_and_generation"
    add_index :ledger_entries, [ :user_id, :kind, :source_type, :source_id, :generation ],
              unique: true, nulls_not_distinct: true,
              name: "index_awards_on_user_kind_source_and_generation"
  end
end
