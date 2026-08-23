# frozen_string_literal: true

# `image_url` used to hold a placehold.co address, written by the catalogue
# import. The CSP allows images from this site, data and blob only, so every
# one of those reached the shopper as a broken image, and the column now
# refuses anything that is not a path on this site.
#
# Clearing them rather than rewriting them: there is no picture behind a
# placeholder URL to keep, and an item with none falls back to
# `ShopItem::UNPICTURED`, which says so honestly.
class ClearRemoteShopItemImageUrls < ActiveRecord::Migration[8.0]
  def up
    execute <<~SQL.squish
      UPDATE shop_items
         SET image_url = NULL
       WHERE image_url IS NOT NULL
         AND (image_url NOT LIKE '/%' OR image_url LIKE '//%')
    SQL
  end

  # The addresses were placeholders for pictures that never existed, so there
  # is nothing to put back.
  def down = nil
end
