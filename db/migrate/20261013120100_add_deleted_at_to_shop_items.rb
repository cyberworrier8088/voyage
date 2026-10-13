# frozen_string_literal: true

class AddDeletedAtToShopItems < ActiveRecord::Migration[8.1]
  def change
    add_column :shop_items, :deleted_at, :datetime
    add_index :shop_items, :deleted_at, where: "deleted_at IS NOT NULL"
  end
end
