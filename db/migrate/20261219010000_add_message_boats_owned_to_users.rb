# frozen_string_literal: true

class AddMessageBoatsOwnedToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :message_boats_owned, :integer, null: false, default: 0
  end
end
