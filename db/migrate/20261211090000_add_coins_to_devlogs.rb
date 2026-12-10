# frozen_string_literal: true

class AddCoinsToDevlogs < ActiveRecord::Migration[8.1]
  def up
    add_column :devlogs, :coins, :integer, null: false, default: 0
    add_column :devlogs, :carried_seconds, :integer, null: false, default: 0
    # Devlogs written under the flat rule keep its 2 coins.
    execute "UPDATE devlogs SET coins = 2"
  end

  def down
    remove_column :devlogs, :carried_seconds
    remove_column :devlogs, :coins
  end
end
