# frozen_string_literal: true

module Airtable
  # Rewritten on every status change, so the base always carries the current state, not a row per status change.
  class TransactionRow
    STATUS = { "placed" => "pending", "approved" => "pending", "awaiting_verification" => "pending",
               "on_hold" => "pending", "fulfilled" => "fulfilled", "refunded" => "refunded",
               "rejected" => "cancelled", "cancelled" => "cancelled" }.freeze

    def self.for(order) = new(order).fields

    def initialize(order)
      @order = order
      @user = order.user
    end

    # An upsert keeps any field it isn't sent, so "Fulfilled At" goes as nil to clear it after a reopen.
    def fields
      {
        Schema::TRANSACTION_KEY => "voyage-order-#{@order.id}",
        Schema::USER_KEY => @user.id.to_s,
        "Item" => @order.item_name,
        "Quantity" => @order.quantity,
        "Region" => ShopItemRegion::LABELS.fetch(@order.region),
        "Coins" => @order.total_coins,
        "Status" => STATUS.fetch(@order.status),
        "Purchased At" => @order.created_at.utc.iso8601,
        "Refunded At" => @order.refunded_at&.utc&.iso8601,
        "User Note" => @order.user_note.presence,
        "Admin Note" => @order.admin_note.presence
      }.compact.merge("Fulfilled At" => @order.fulfilled_at&.utc&.iso8601)
    end
  end
end
