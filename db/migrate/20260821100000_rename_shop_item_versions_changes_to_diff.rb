# frozen_string_literal: true

# `changes` is a name Active Record owns (Dirty#changes), so instantiating any
# ShopItemVersion blew up. The column is a diff of from/to pairs; it may as
# well be called one.
# Guarded, because `CreateShop` was corrected to make the column `diff` in the
# first place before either migration was committed. On any database built from
# this repository the rename therefore has nothing to rename, and an
# unconditional `rename_column` takes `db:migrate` down on a fresh checkout.
# The migration stays rather than being deleted so a database that really did
# get the old column still has the step that fixes it.
class RenameShopItemVersionsChangesToDiff < ActiveRecord::Migration[8.0]
  def change
    return unless column_exists?(:shop_item_versions, :changes)

    rename_column :shop_item_versions, :changes, :diff
  end
end
