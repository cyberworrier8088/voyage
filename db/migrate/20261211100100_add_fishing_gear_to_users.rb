# frozen_string_literal: true

class AddFishingGearToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :fishing_rod, :string
    add_column :users, :fishing_bait, :string
  end
end
