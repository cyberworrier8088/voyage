# frozen_string_literal: true

class AddShippingAddressToShopOrders < ActiveRecord::Migration[8.1]
  def change
    add_column :shop_orders, :shipping_name, :string
    add_column :shop_orders, :shipping_address, :text
  end
end
