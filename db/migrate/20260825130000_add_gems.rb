# frozen_string_literal: true

# Gems: second currency, awarded for high-quality work.
class AddGems < ActiveRecord::Migration[8.0]
  def change
    add_column :ledger_entries, :gems, :integer, null: false, default: 0
    add_column :projects, :high_quality, :boolean, null: false, default: false
    add_column :shop_items, :gem_cost, :integer, null: false, default: 0
    add_column :shop_orders, :unit_gems, :integer, null: false, default: 0
    add_column :shop_orders, :total_gems, :integer, null: false, default: 0
  end
end
