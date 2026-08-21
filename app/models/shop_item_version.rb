# frozen_string_literal: true

# What an admin did to a shop item, one row per save. Append-only; the shop's
# answer to ProjectEvent. `changes` carries from/to pairs for the item's own
# columns and for the nested things that moved (a region price, a source, a
# sale), so the history reads without joining anything.
class ShopItemVersion < ApplicationRecord
  belongs_to :shop_item
  belongs_to :actor, class_name: "User", optional: true

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
end
