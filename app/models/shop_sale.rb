# frozen_string_literal: true

class ShopSale < ApplicationRecord
  belongs_to :shop_item

  # Zero is not a sale price: a 0-coin item reads as a freebie at the till.
  validates :coins, numericality: { greater_than: 0, only_integer: true }
  validates :starts_at, :ends_at, presence: true
  validates :label, length: { maximum: 80 }, allow_blank: true
  validate :ends_after_it_starts
  validate :does_not_overlap_another

  scope :enabled, -> { where(enabled: true) }
  scope :live, ->(at: Time.current) { enabled.where(starts_at: ..at, ends_at: at..) }
  scope :upcoming, ->(at: Time.current) { where("starts_at > ?", at).order(:starts_at) }
  scope :over, ->(at: Time.current) { where("ends_at < ?", at).order(ends_at: :desc) }

  def live?(at: Time.current) = enabled? && starts_at <= at && at <= ends_at

  def upcoming?(at: Time.current) = starts_at > at

  def over?(at: Time.current) = ends_at < at

  def summary = "#{coins} coins, #{starts_at.strftime('%d %b %H:%M')} to #{ends_at.strftime('%d %b %H:%M')}"

  private

  def ends_after_it_starts
    return if starts_at.blank? || ends_at.blank?
    return if ends_at > starts_at

    errors.add(:ends_at, "has to be after the sale starts")
  end

  # Two enabled sales at once would leave the shop guessing which price to charge.
  def does_not_overlap_another
    return if !enabled? || shop_item.nil? || starts_at.blank? || ends_at.blank?

    clash = shop_item.shop_sales.enabled.where.not(id: id)
                     .where("starts_at <= ? AND ends_at >= ?", ends_at, starts_at)
    errors.add(:base, "It overlaps another sale on this item") if clash.exists?
  end
end
