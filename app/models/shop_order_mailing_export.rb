# frozen_string_literal: true

require "csv"

# Mailing rows for the orders on the fulfilment page. Shipping addresses are stored as free text, one line each,
# so they are split by position: the "city, state, postal" line is the last line that has a comma.
class ShopOrderMailingExport
  # No rubber stamp field exists on orders yet, so every row says No.
  COLUMNS = [
    "First name", "Last name", "Address line 1", "Address line 2", "City", "State/Province",
    "Zip/Postal code", "Country", "Email", "Phone", "Rubber stamps"
  ].freeze

  FORMULA_START = ShopOrderExport::FORMULA_START

  def initialize(orders)
    @orders = orders
  end

  def filename = "mailing-#{Date.current.iso8601}.csv"

  def to_csv
    CSV.generate do |csv|
      csv << COLUMNS
      @orders.reorder(:id).find_each { |order| csv << row(order) }
    end
  end

  private

  def row(order)
    first_name, last_name = order.shipping_name.to_s.strip.split(/\s+/, 2)
    line_1, line_2, city, state, postal, country = address_parts(order.shipping_address)
    [ first_name, last_name, line_1, line_2, city, state, postal, country, order.user.email, order.user.phone, "No" ]
      .map { |value| safe(value.presence) }
  end

  def address_parts(address)
    line_1, *rest = address.to_s.split("\n").map(&:strip).compact_blank
    index = rest.rindex { |line| line.include?(",") }
    return [ line_1, rest.join(", "), nil, nil, nil, nil ] if index.nil?

    city, state, postal = locality_parts(rest[index])
    [ line_1, rest[0...index].join(", "), city, state, postal, rest[(index + 1)..].join(", ") ]
  end

  # "City, State, Postal" or "City, Postal": a two-part line is read as city and postal, since a UK postcode
  # sits there without a state.
  def locality_parts(line)
    city, *rest = line.split(",").map(&:strip).compact_blank
    case rest.size
    when 0 then [ city, nil, nil ]
    when 1 then [ city, nil, rest.first ]
    else [ city, rest.first, rest.drop(1).join(", ") ]
    end
  end

  def safe(value)
    return value unless value.is_a?(String) && value.match?(FORMULA_START)

    "'#{value}"
  end
end
