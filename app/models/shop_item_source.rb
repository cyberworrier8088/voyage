# frozen_string_literal: true

# Where an item ships from in one region: the vendor the price came from, kept
# for the admin who has to actually send one. An item can have several per
# region, which is what the catalogue's [1][2][3] markers were.
class ShopItemSource < ApplicationRecord
  belongs_to :shop_item

  enum :region, ShopItemRegion.regions, validate: true

  validates :vendor, presence: true
  validates :url, presence: true,
                  format: { with: HttpUrl::FORMAT, message: HttpUrl::MESSAGE }

  def label = ShopItemRegion::LABELS.fetch(region)
end
