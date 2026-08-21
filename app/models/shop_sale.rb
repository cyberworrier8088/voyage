# frozen_string_literal: true

# A temporary price override. The window is explicit on both ends so nothing
# has to remember to end a sale; the shop just stops honouring it.
class ShopSale < ApplicationRecord
  belongs_to :shop_item

  validates :coins, numericality: { greater_than_or_equal_to: 0, only_integer: true }
  validates :starts_at, :ends_at, presence: true
  validate :ends_after_it_starts

  def live?(at: Time.current) = starts_at <= at && at <= ends_at

  private

  def ends_after_it_starts
    return if starts_at.blank? || ends_at.blank?
    return if ends_at > starts_at

    errors.add(:ends_at, "has to be after the sale starts")
  end
end
