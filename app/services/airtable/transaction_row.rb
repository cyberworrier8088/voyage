# frozen_string_literal: true

module Airtable
  # One shop order as the transactions base sees it. Written when the order is
  # placed and rewritten on fulfil or refund, so the base always carries the
  # current state of the till rather than a row per status change.
  class TransactionRow
    # The base's select vocabulary predates the shop's own statuses, so the
    # words are translated here instead of at every call site.
    STATUS = { "placed" => "pending", "fulfilled" => "fulfilled", "refunded" => "refunded" }.freeze

    def self.for(order) = new(order).fields

    def initialize(order)
      @order = order
      @user = order.user
    end

    def fields
      {
        Schema::TRANSACTION_KEY => "voyage-order-#{@order.id}",
        Schema::USER_KEY => @user.hca_id,
        "Item" => @order.item_name,
        "Quantity" => @order.quantity,
        "Region" => ShopItemRegion::LABELS.fetch(@order.region),
        "Coins" => @order.total_coins,
        "Status" => STATUS.fetch(@order.status),
        "Purchased At" => @order.created_at.utc.iso8601,
        "Fulfilled At" => @order.fulfilled_at&.utc&.iso8601,
        "Refunded At" => @order.refunded_at&.utc&.iso8601,
        "User Note" => @order.user_note.presence,
        "Admin Note" => @order.admin_note.presence
      }.compact
    end
  end
end
