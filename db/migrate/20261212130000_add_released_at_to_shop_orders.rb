# frozen_string_literal: true

class AddReleasedAtToShopOrders < ActiveRecord::Migration[8.1]
  def change
    add_column :shop_orders, :released_at, :datetime
  end
end
