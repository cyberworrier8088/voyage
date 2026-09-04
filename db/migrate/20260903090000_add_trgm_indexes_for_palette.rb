# frozen_string_literal: true

# Keeps the palette's unanchored ILIKE lookups index-assisted as tables grow.
class AddTrgmIndexesForPalette < ActiveRecord::Migration[8.1]
  def change
    enable_extension "pg_trgm"

    add_index :users, :name, using: :gin, opclass: :gin_trgm_ops,
              name: "index_users_on_name_trgm"
    add_index :users, :username, using: :gin, opclass: :gin_trgm_ops,
              name: "index_users_on_username_trgm"
    add_index :projects, :title, using: :gin, opclass: :gin_trgm_ops,
              name: "index_projects_on_title_trgm"
    add_index :shop_orders, :item_name, using: :gin, opclass: :gin_trgm_ops,
              name: "index_shop_orders_on_item_name_trgm"
  end
end
