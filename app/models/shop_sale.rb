# frozen_string_literal: true

# A temporary price override. The window is explicit on both ends so nothing
# has to remember to end a sale; the shop just stops honouring it.
class ShopSale < ApplicationRecord
  belongs_to :shop_item

  # Zero is not a sale price: a 0-coin item reads as a freebie at the till
  # and a mispriced one everywhere else. Prices start at one.
  validates :coins, numericality: { greater_than: 0, only_integer: true }
  validates :starts_at, :ends_at, presence: true
  validate :ends_after_it_starts

  # The relation form of `live?`, for the admin's "end this sale" lookup.
  scope :live, -> (at: Time.current) { where(starts_at: ..at, ends_at: at..) }

  def live?(at: Time.current) = starts_at <= at && at <= ends_at

  private

  def ends_after_it_starts
    return if starts_at.blank? || ends_at.blank?
    return if ends_at > starts_at

    errors.add(:ends_at, "has to be after the sale starts")
  end
end
