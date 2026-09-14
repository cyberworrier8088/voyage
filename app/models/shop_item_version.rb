# frozen_string_literal: true

class ShopItemVersion < ApplicationRecord
  belongs_to :shop_item
  belongs_to :actor, class_name: "User", optional: true

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
end
