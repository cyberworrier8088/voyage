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
  validates :unit_coins, :total_coins, :unit_gems, :total_gems,
            numericality: { greater_than_or_equal_to: 0, only_integer: true }
  validates :user_note, length: { maximum: 500 }, allow_blank: true
  validates :admin_note, length: { maximum: 2_000 }, allow_blank: true
  validates :external_note, length: { maximum: 500 }, allow_blank: true

  # The whole purchase in one locked step: the balance check and the write are
  # one transaction so two tabs cannot both spend the same coins, and the stock
  # check and decrement are one step for the same reason.
  #
  # Returns the order: persisted when it worked, otherwise an unsaved record
  # carrying the reason in `errors`, so the page can say why in a sentence.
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
    # A zero price is a mispriced region or sale, never a freebie: refuse the
    # till rather than hand out coins' worth of stock for nothing.
    if unit_coins.to_i < 1
      order.errors.add(:base, "That item is not priced for your region right now.")
      return order
    end
    order.unit_coins = unit_coins
    order.total_coins = total_coins
    # Gems are the second half of a price, not an alternative to the first: an
    # item asking for them is charged both. Nearly every item asks for none,
    # and zero here is the ordinary case rather than a special one.
    order.unit_gems = item.gem_cost
    order.total_gems = item.gem_cost * order.quantity

    # The page says what it will charge, and this is where that promise is
    # kept: a sale that ended (or an admin repricing) between the page load
    # and the till refuses rather than silently charging the new price. The
    # expected prices ride in from the form; a caller that does not send
    # them (nil) has made no promise to keep.
    if (expected_unit_coins.present? && expected_unit_coins.to_i != unit_coins) ||
       (expected_unit_gems.present? && expected_unit_gems.to_i != order.unit_gems)
      order.errors.add(:base, "The price changed while you were deciding: it is now "                               "#{order.each_line} each. Nothing was charged; "                               "check the new price and try again.")
      return order
    end

    transaction do
      user.lock!
      item.lock!
      # Stock is judged first: "only 1 left" beats "you can't afford two".
      # Both reads sit under their row locks, so neither check races.
      unless item.in_stock?(order.quantity)
        order.errors.add(:base, "Only #{item.stock} left in stock.")
        next
      end
      if user.spendable_coins < total_coins
        order.errors.add(:base, "That would cost #{total_coins} coins, and you have " \
                                "#{user.spendable_coins} to spend.")
        next
      end
      # Checked after the coins so the sentence a buyer sees names the thing
      # they are actually short of, and under the same lock for the same
      # reason: two tabs must not spend one gem twice.
      if order.total_gems.positive? && user.spendable_gems < order.total_gems
        gems = order.total_gems
        order.errors.add(:base, "That would cost #{gems} #{'gem'.pluralize(gems)}, " \
                                "and you have #{user.spendable_gems}.")
        next
      end

      # The row-count guard is the stock check under concurrency: two tills
      # cannot both take the last one. The order only persists once the
      # decrement has actually landed, since saving first would hold the buyer's
      # coins for a purchase that never happened.
      item.take_from_stock!(order.quantity) or
        begin
          order.errors.add(:base, "It just sold out under you.")
          # Not a validation failure: a lost race. Roll back so the buyer's
          # coins stay spendable instead of being held by an order that
          # never happened; the error above still reaches the page.
          raise ActiveRecord::Rollback
        end
      order.option_values = option_labels(item, option_value_ids)
      order.save!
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

  # What this order cost, as a sentence. One method rather than the same
  # `if gems` written into the category, the orders list and the refund
  # confirmation, which is three places for the gems to be forgotten.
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

  # Under the row lock so two staff pages acting at once settle to one
  # outcome: the second `placed?` read sees the first one's write.
  # `note:` is what the buyer sees in their fulfilled notice and on their own
  # order (a tracking number, or when to expect it). Optional, and separate
  # from `admin_note`.
  def fulfil!(actor:, note: nil)
    with_lock do
      return false unless placed?

      update!(status: :fulfilled, fulfilled_by: actor, fulfilled_at: Time.current,
             external_note: note.presence)
    end
    true
  end

  # Puts the coins and gems back and puts the stock back. Both currencies come
  # back by the status alone: `spent_coins` and `spent_gems` skip a refunded
  # order, so there is nothing to write back. Idempotent by status: a
  # double-click refunds once.
  # Locked like `fulfil!`, and doubly so here: two refunds slipping through
  # together would put the stock back twice.
  def refund!(actor:)
    with_lock do
      return false unless placed?

      update!(status: :refunded, refunded_by: actor, refunded_at: Time.current)
      shop_item.return_to_stock!(quantity)
    end
    # `return_to_stock!` no-ops to nil on unlimited stock; a refund either
    # happened or raised, so the answer to "did it work?" is just yes.
    true
  end
end
