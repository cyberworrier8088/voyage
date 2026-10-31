# frozen_string_literal: true

class CreateSavedShopItems < ActiveRecord::Migration[8.1]
  def change
    create_table :saved_shop_items do |t|
      t.references :user, null: false, foreign_key: true, index: false
      t.references :shop_item, null: false, foreign_key: true
      t.timestamps
    end
    add_index :saved_shop_items, %i[user_id shop_item_id], unique: true
  end
end
