# frozen_string_literal: true

# `changes` is a name Active Record owns (Dirty#changes), so instantiating any
# ShopItemVersion blew up. The column is a diff of from/to pairs; it may as
# well be called one.
class RenameShopItemVersionsChangesToDiff < ActiveRecord::Migration[8.0]
  def change
    rename_column :shop_item_versions, :changes, :diff
  end
end
