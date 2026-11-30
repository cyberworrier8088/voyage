class AddCancelledAtToShopOrders < ActiveRecord::Migration[8.1]
  def change
    add_column :shop_orders, :cancelled_at, :datetime
  end
end
