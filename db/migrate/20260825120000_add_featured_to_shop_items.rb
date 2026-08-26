# frozen_string_literal: true

# Featured flag: pins item to top of its category and All. Indexed because categories order on it.
class AddFeaturedToShopItems < ActiveRecord::Migration[8.0]
  def change
    add_column :shop_items, :featured, :boolean, null: false, default: false
    add_index :shop_items, :featured, where: "featured"
  end
end
