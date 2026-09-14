# frozen_string_literal: true

class ShopItemSource < ApplicationRecord
  belongs_to :shop_item

  enum :region, ShopItemRegion.regions, validate: true

  validates :vendor, presence: true
  validates :url, presence: true,
                  format: { with: HttpUrl::FORMAT, message: HttpUrl::MESSAGE }

  def label = ShopItemRegion::LABELS.fetch(region)
end
