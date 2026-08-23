# frozen_string_literal: true

# One trip to the till. Everything the receipt needs is snapshotted onto the
# row (item name, unit price, chosen options), so repricing or renaming the
# catalogue afterwards never rewrites history.
#
# Statuses do not delete: a fulfilled or refunded order stays on the list,
# marked. Only an admin moves a status; the buyer has no undo.
class ShopOrder < ApplicationRecord
  enum :status, { placed: 0, fulfilled: 1, refunded: 2 }, validate: true, default: :placed

  # Borrowed from the catalogue rather than restated, so the two cannot drift.
  # Without an enum here `region` was a bare integer column, and `place` handing
  # it the string "canada" cast it to 0: every order recorded itself as USA, and
  # the orders page raised looking the number up in a table keyed by name.
  enum :region, ShopItemRegion.regions, validate: true

  belongs_to :user
  belongs_to :shop_item
  belongs_to :fulfilled_by, class_name: "User", optional: true
  belongs_to :refunded_by, class_name: "User", optional: true

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  validates :quantity, numericality: { greater_than_or_equal_to: 1, only_integer: true }
  validates :unit_coins, :total_coins,
            numericality: { greater_than_or_equal_to: 0, only_integer: true }
  validates :user_note, length: { maximum: 500 }, allow_blank: true
  validates :admin_note, length: { maximum: 2_000 }, allow_blank: true

  # The whole purchase in one locked step: the balance check and the write are
  # one transaction so two tabs cannot both spend the same coins, and the stock
  # check and decrement are one step for the same reason.
  #
  # Returns the order — persisted when it worked, otherwise an unsaved record
  # carrying the reason in `errors`, so the page can say why in a sentence.
  def self.place(user:, item:, region:, quantity:, option_value_ids: [], user_note: nil)
    region_row = item.region_row(region)
    order = new(user: user, shop_item: item, item_name: item.name, region: region,
                quantity: quantity.to_i, status: :placed, user_note: user_note.presence)

    if region_row.nil? || !region_row.available?
      order.errors.add(:base, "That item does not ship to your region.")
      return order
    end
    unless item.active?
      order.errors.add(:base, "#{item.name} is not available right now.")
      return order
    end
    if order.quantity < 1
      order.errors.add(:base, "At least one, please.")
      return order
    end

    unit_coins = item.price_in(region)
    total_coins = unit_coins * order.quantity
    order.unit_coins = unit_coins
    order.total_coins = total_coins

    transaction do
      user.lock!
      if user.spendable_coins < total_coins
        order.errors.add(:base, "That would cost #{total_coins} coins, and you have " \
                                "#{user.spendable_coins} to spend.")
        next
      end

      item.lock!
      if item.in_stock?(order.quantity)
        order.option_values = option_labels(item, option_value_ids)
        order.save!
        # The row-count guard is the stock check under concurrency: two tills
        # cannot both take the last one.
        item.take_from_stock!(order.quantity) or
          order.errors.add(:base, "It just sold out under you.")
      else
        order.errors.add(:base, "Only #{item.stock} left in stock.")
      end
    end

    order
  end

  # Labels snapshotted from the values the form ticked. A value that belongs to
  # another item, or is switched off, is simply not carried over.
  def self.option_labels(item, ids)
    values = ShopOptionValue.where(id: Array(ids)).joins(:shop_item_option)
                            .where(shop_item_option: { shop_item_id: item.id }, available: true)
    values.index_by(&:id).values.sort_by { |v| v.shop_item_option.position }
          .map(&:label)
  end
  private_class_method :option_labels

  # --- Admin actions -----------------------------------------------------

  def fulfil!(actor:)
    return false unless placed?

    update!(status: :fulfilled, fulfilled_by: actor, fulfilled_at: Time.current)
  end

  # Puts the coins back and puts the stock back. Idempotent by status: a
  # double-click refunds once.
  def refund!(actor:)
    return false unless placed?

    transaction do
      update!(status: :refunded, refunded_by: actor, refunded_at: Time.current)
      shop_item.return_to_stock!(quantity)
    end
  end
end
