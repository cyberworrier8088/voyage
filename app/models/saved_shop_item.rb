# frozen_string_literal: true

class SavedShopItem < ApplicationRecord
  belongs_to :user
  belongs_to :shop_item

  validates :shop_item_id, uniqueness: { scope: :user_id }

  after_create_commit -> { Campaigns::Progress.record!(user: user, kind: :save_shop_item, subject: shop_item) }
end
