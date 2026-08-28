# frozen_string_literal: true

# A vendor an item ships from in one region. An item can have several per
# region (the catalogue's [1][2][3] markers).
class ShopItemSource < ApplicationRecord
  belongs_to :shop_item

  enum :region, ShopItemRegion.regions, validate: true

  validates :vendor, presence: true
  validates :url, presence: true,
                  format: { with: HttpUrl::FORMAT, message: HttpUrl::MESSAGE }

  def label = ShopItemRegion::LABELS.fetch(region)
end
