# frozen_string_literal: true

# Item name, price and options are snapshotted onto the row so repricing or
# renaming the catalogue later doesn't rewrite past orders. Statuses only
# move forward (placed -> fulfilled/refunded); no undo.
class ShopOrder < ApplicationRecord
  enum :status, { placed: 0, fulfilled: 1, refunded: 2 }, validate: true, default: :placed

  # Reuses ShopItemRegion.regions rather than a separate enum so the two can't
  # drift out of sync.
  enum :region, ShopItemRegion.regions, validate: true

  belongs_to :user
  belongs_to :shop_item
  belongs_to :fulfilled_by, class_name: "User", optional: true
  belongs_to :refunded_by, class_name: "User", optional: true

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  validates :quantity, numericality: { greater_than_or_equal_to: 1, only_integer: true }
  validates :unit_coins, :total_coins, :unit_gems, :total_gems,
            numericality: { greater_than_or_equal_to: 0, only_integer: true }
  validates :user_note, length: { maximum: 500 }, allow_blank: true
  validates :admin_note, length: { maximum: 2_000 }, allow_blank: true
  validates :external_note, length: { maximum: 500 }, allow_blank: true

  # Balance check + write, and stock check + decrement, are each one
  # transaction so two tabs can't both spend the same coins or stock.
  # Returns the order: persisted if it worked, else unsaved with `errors` set.
  def self.place(user:, item:, region:, quantity:, option_value_ids: [], user_note: nil,
                 expected_unit_coins: nil, expected_unit_gems: nil)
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
    # A zero price means a mispriced region/sale, not a freebie.
    if unit_coins.to_i < 1
      order.errors.add(:base, "That item is not priced for your region right now.")
      return order
    end
    order.unit_coins = unit_coins
    order.total_coins = total_coins
    order.unit_gems = item.gem_cost
    order.total_gems = item.gem_cost * order.quantity

    # Refuse if the price moved since the page loaded (sale ended, admin
    # repriced) instead of silently charging the new price. A caller that
    # sends no expected_* (nil) made no promise to keep.
    if (expected_unit_coins.present? && expected_unit_coins.to_i != unit_coins) ||
       (expected_unit_gems.present? && expected_unit_gems.to_i != order.unit_gems)
      order.errors.add(:base, "The price changed while you were deciding: it is now "                               "#{order.each_line} each. Nothing was charged; "                               "check the new price and try again.")
      return order
    end

    transaction do
      user.lock!
      item.lock!
      # Stock checked before balance: "only 1 left" beats "you can't afford two".
      unless item.in_stock?(order.quantity)
        order.errors.add(:base, "Only #{item.stock} left in stock.")
        next
      end
      if user.spendable_coins < total_coins
        order.errors.add(:base, "That would cost #{total_coins} coins, and you have " \
                                "#{user.spendable_coins} to spend.")
        next
      end
      # Checked after coins so the error names what they're actually short of.
      if order.total_gems.positive? && user.spendable_gems < order.total_gems
        gems = order.total_gems
        order.errors.add(:base, "That would cost #{gems} #{'gem'.pluralize(gems)}, " \
                                "and you have #{user.spendable_gems}.")
        next
      end

      # take_from_stock! is the real concurrency-safe stock check (row-count
      # guard); order.save! only runs after it succeeds.
      item.take_from_stock!(order.quantity) or
        begin
          order.errors.add(:base, "It just sold out under you.")
          # Lost race, not a validation failure: roll back so nothing is held
          # against an order that never happened.
          raise ActiveRecord::Rollback
        end
      order.option_values = option_labels(item, option_value_ids)
      order.save!
    end

    order
  end

  # Skips any value belonging to another item or switched off.
  def self.option_labels(item, ids)
    values = ShopOptionValue.where(id: Array(ids)).joins(:shop_item_option)
                            .where(shop_item_option: { shop_item_id: item.id }, available: true)
    values.index_by(&:id).values.sort_by { |v| v.shop_item_option.position }
          .map(&:label)
  end
  private_class_method :option_labels

  def price_line
    line = "#{total_coins} #{'coin'.pluralize(total_coins)}"
    return line if total_gems.zero?

    "#{line} and #{total_gems} #{'gem'.pluralize(total_gems)}"
  end

  # The same sentence per unit, for the price-change refusal at the till.
  def each_line
    line = "#{unit_coins} #{'coin'.pluralize(unit_coins)}"
    return line if unit_gems.zero?

    "#{line} and #{unit_gems} #{'gem'.pluralize(unit_gems)}"
  end

  # --- Admin actions -----------------------------------------------------

  # `note:` is buyer-facing (shown in their fulfilled notice), separate from
  # `admin_note`.
  def fulfil!(actor:, note: nil)
    with_lock do
      return false unless placed?

      update!(status: :fulfilled, fulfilled_by: actor, fulfilled_at: Time.current,
             external_note: note.presence)
    end
    true
  end

  # Coins/gems come back implicitly: spent_coins/spent_gems skip refunded
  # orders. Idempotent by status (double-click refunds once); locked to
  # prevent double-crediting stock.
  def refund!(actor:)
    with_lock do
      return false unless placed?

      update!(status: :refunded, refunded_by: actor, refunded_at: Time.current)
      shop_item.return_to_stock!(quantity)
    end
    true
  end
end
