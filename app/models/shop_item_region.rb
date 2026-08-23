# frozen_string_literal: true

# What one item costs in one region, in hours. Coins are worked out at read
# time (hours x ShopItem::COINS_PER_HOUR) so the dial stays a constant, and a
# flash sale overrides it without touching these rows.
class ShopItemRegion < ApplicationRecord
  # The nine columns of the catalogue. The integers are the stored values.
  enum :region, {
    usa: 0, canada: 1, india: 2, asia: 3, europe: 4,
    uk: 5, oceania: 6, africa: 7, south_america: 8
  }, validate: true

  LABELS = {
    "usa" => "USA", "canada" => "Canada", "india" => "India", "asia" => "Asia",
    "europe" => "Europe (EU)", "uk" => "UK", "oceania" => "Oceania",
    "africa" => "Africa", "south_america" => "South America"
  }.freeze

  belongs_to :shop_item

  validates :hours, numericality: { greater_than_or_equal_to: 0, only_integer: true }
  # An offered region must cost something. Zero hours would price the item at
  # 0 coins: a blank form field would read as a free one at the till.
  validates :hours, numericality: { greater_than: 0, only_integer: true }, if: :available?
  validates :region, uniqueness: { scope: :shop_item_id }

  def label = LABELS.fetch(region)

  # A row with a verdict ("BANNED - no WPC approval") records why the region
  # cannot buy it; the item is not offered there however many hours it lists.
  def available? = unavailable_reason.blank?
end
