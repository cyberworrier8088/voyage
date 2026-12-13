# frozen_string_literal: true

require "csv"

# Mailing rows for the orders on the fulfilment page. Shipping addresses are stored as free text, one line each,
# so they are split by position.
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

  # Addresses from Hack Club Auth are written as line 1, line 2, "city, state, postal", country (User#address_lines),
  # with blank parts left out, so they are read from both ends.
  def address_parts(address)
    lines = address.to_s.split("\n").map(&:strip).compact_blank
    case lines.size
    when 0, 1 then [ lines.first, nil, nil, nil, nil, nil ]
    when 2 then [ lines.first, nil, *locality_parts(lines.last), nil ]
    else [ lines.first, lines[1...-2].join(", "), *locality_parts(lines[-2]), lines.last ]
    end
  end

  # "City, State, Postal", "City, Postal" or "City, State": a second part with a digit in it is a postal code.
  def locality_parts(line)
    city, *rest = line.split(",").map(&:strip).compact_blank
    case rest.size
    when 0 then [ city, nil, nil ]
    when 1 then rest.first.match?(/\d/) ? [ city, nil, rest.first ] : [ city, rest.first, nil ]
    else [ city, rest.first, rest.drop(1).join(", ") ]
    end
  end

  def safe(value)
    return value unless value.is_a?(String) && value.match?(FORMULA_START)

    "'#{value}"
  end
end
