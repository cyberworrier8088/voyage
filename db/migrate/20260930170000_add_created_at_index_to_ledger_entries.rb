# frozen_string_literal: true

class AddCreatedAtIndexToLedgerEntries < ActiveRecord::Migration[8.1]
  disable_ddl_transaction!

  def change
    add_index :ledger_entries, [ :created_at, :id ], algorithm: :concurrently
  end
end
