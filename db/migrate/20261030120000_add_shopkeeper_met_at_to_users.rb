# frozen_string_literal: true

class AddShopkeeperMetAtToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :shopkeeper_met_at, :datetime
  end
end
