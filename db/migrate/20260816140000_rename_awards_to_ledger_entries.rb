# frozen_string_literal: true

# The table was called `awards` when the only thing in it was a payout. It now
# holds every act worth recording, including zero-coin ones the organisers read
# and participants never see, so the name it carries is the ledger's.
#
# rename_table carries the indexes and the foreign keys with it, so there is
# nothing else to move.
class RenameAwardsToLedgerEntries < ActiveRecord::Migration[8.1]
  def change
    rename_table :awards, :ledger_entries
  end
end
