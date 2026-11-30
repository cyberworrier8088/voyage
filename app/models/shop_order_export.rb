# frozen_string_literal: true

require "csv"

class ShopOrderExport
  COLUMNS = {
    "Order" => :id,
    "Placed" => ->(order) { order.created_at.utc.iso8601 },
    "Status" => :status,
    "Item" => :item_name,
    "Options" => ->(order) { Array(order.option_values).join(", ") },
    "Quantity" => :quantity,
    "Region" => ->(order) { ShopItemRegion::LABELS[order.region] },
    "Coins" => :total_coins,
    "Gems" => :total_gems,
    "Buyer" => ->(order) { order.user.display_name },
    "Email" => ->(order) { order.user.email },
    "Slack ID" => ->(order) { order.user.slack_id },
    "Ship to" => :shipping_name,
    "Address" => :shipping_address,
    "Buyer note" => :user_note,
    "Note to buyer" => :external_note,
    "Fulfilled" => ->(order) { order.fulfilled_at&.utc&.iso8601 }
  }.freeze

  # Spreadsheet apps run a cell starting with one of these as a formula.
  FORMULA_START = /\A[=+\-@\t\r]/

  def initialize(orders)
    @orders = orders
  end

  def filename = "orders-#{Date.current.iso8601}.csv"

  def to_csv
    CSV.generate do |csv|
      csv << COLUMNS.keys
      @orders.reorder(:id).find_each do |order|
        csv << COLUMNS.values.map { |column| safe(column.is_a?(Proc) ? column.call(order) : order.public_send(column)) }
      end
    end
  end

  private

  def safe(value)
    return value unless value.is_a?(String) && value.match?(FORMULA_START)

    "'#{value}"
  end
end
