# frozen_string_literal: true

module ReviewPayoutsHelper
  def money(cents) = number_to_currency(cents / 100.0, unit: "$")
end
