# frozen_string_literal: true

class AddStockTakenToShopOrders < ActiveRecord::Migration[8.1]
  def up
    add_column :shop_orders, :stock_taken, :integer, default: 0, null: false

    # Only checkout takes stock, and checkout never charges zero coins; rewards are free and take none.
    execute <<~SQL.squish
      UPDATE shop_orders SET stock_taken = shop_orders.quantity
      FROM shop_items
      WHERE shop_items.id = shop_orders.shop_item_id
        AND shop_items.stock IS NOT NULL
        AND shop_orders.total_coins > 0
        AND shop_orders.status IN (0, 3, 4, 6)
    SQL
  end

  def down
    remove_column :shop_orders, :stock_taken
  end
end
