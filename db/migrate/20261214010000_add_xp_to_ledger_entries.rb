# frozen_string_literal: true

class AddXpToLedgerEntries < ActiveRecord::Migration[8.1]
  def up
    add_column :ledger_entries, :xp, :integer, default: 0, null: false
    # Levels were computed from coins, so every existing row carries its coins as XP and no level changes.
    execute "UPDATE ledger_entries SET xp = coins"
  end

  def down
    remove_column :ledger_entries, :xp
  end
end
