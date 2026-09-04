# frozen_string_literal: true

# A grant can now be reversed and later granted again (an admin reverting an
# approval). `generation` numbers the grant rounds per (user, kind, source),
# so the re-grant gets its own unique slot instead of colliding with round 0.
class AddGenerationToLedgerEntries < ActiveRecord::Migration[8.1]
  def change
    add_column :ledger_entries, :generation, :integer, default: 0, null: false

    remove_index :ledger_entries, name: "index_awards_on_user_kind_and_source"
    add_index :ledger_entries, [ :user_id, :kind, :source_type, :source_id, :generation ],
              unique: true, name: "index_awards_on_user_kind_source_and_generation"
  end
end
