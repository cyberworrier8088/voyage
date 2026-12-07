# frozen_string_literal: true

class AddShopRegionToUsers < ActiveRecord::Migration[8.1]
  def change
    add_column :users, :shop_region, :string
  end
end
