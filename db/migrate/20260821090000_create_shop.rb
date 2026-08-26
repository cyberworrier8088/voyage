# frozen_string_literal: true

# The shop: items priced per region in hours (coins come off
# ShopItem.coins_for_hours, so the rate lives in one place), orders
# that hold coins until an admin fulfils or refunds them, flash sales that
# override a price for a window, and an append-only version trail per item.
class CreateShop < ActiveRecord::Migration[8.0]
  def change
    create_table :shop_items do |t|
      t.string :name, null: false
      t.integer :tier, null: false, default: 0
      t.text :description
      t.string :image_url
      # Null stock is unlimited. Counted down as orders are placed and back up
      # on a refund.
      t.integer :stock
      t.integer :status, null: false, default: 0
      t.text :fulfilment_instructions

      t.timestamps
    end

    create_table :shop_item_regions do |t|
      t.references :shop_item, null: false, foreign_key: true
      t.integer :region, null: false
      t.integer :hours, null: false
      # Why a region cannot buy it ("BANNED - no WPC approval"), kept for the
      # admin form. A region with no row at all is simply not offered.
      t.string :unavailable_reason

      t.timestamps
    end
    add_index :shop_item_regions, %i[shop_item_id region], unique: true

    create_table :shop_item_sources do |t|
      t.references :shop_item, null: false, foreign_key: true
      t.integer :region, null: false
      t.string :vendor, null: false
      t.string :url, null: false

      t.timestamps
    end

    create_table :shop_item_options do |t|
      t.references :shop_item, null: false, foreign_key: true
      t.string :name, null: false
      t.integer :position, null: false, default: 0

      t.timestamps
    end

    create_table :shop_option_values do |t|
      t.references :shop_item_option, null: false, foreign_key: true
      t.string :label, null: false
      t.boolean :available, null: false, default: true
      t.integer :position, null: false, default: 0

      t.timestamps
    end

    create_table :shop_sales do |t|
      t.references :shop_item, null: false, foreign_key: true
      t.integer :coins, null: false
      t.string :label
      t.datetime :starts_at, null: false
      t.datetime :ends_at, null: false

      t.timestamps
    end

    create_table :shop_orders do |t|
      t.references :user, null: false, foreign_key: true
      t.references :shop_item, null: false, foreign_key: true
      # Snapshots, so a rename or a repriced catalogue never rewrites what was
      # actually agreed at the till.
      t.string :item_name, null: false
      t.integer :region, null: false
      t.jsonb :option_values, null: false, default: []
      t.integer :quantity, null: false, default: 1
      t.integer :unit_coins, null: false
      t.integer :total_coins, null: false
      t.integer :status, null: false, default: 0
      t.text :user_note
      t.text :admin_note
      t.references :fulfilled_by, foreign_key: { to_table: :users }
      t.datetime :fulfilled_at
      t.references :refunded_by, foreign_key: { to_table: :users }
      t.datetime :refunded_at

      t.timestamps
    end
    add_index :shop_orders, :status

    create_table :shop_item_versions do |t|
      t.references :shop_item, null: false, foreign_key: true
      t.references :actor, foreign_key: { to_table: :users }
      t.jsonb :diff, null: false, default: {}

      t.timestamps
    end
  end
end
