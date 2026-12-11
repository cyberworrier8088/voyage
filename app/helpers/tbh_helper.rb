# frozen_string_literal: true

module TbhHelper
  TBH_SUFFIXES = %w[million billion trillion quadrillion quintillion sextillion septillion octillion nonillion decillion
                    undecillion duodecillion tredecillion].freeze

  # Cookie Clicker's style: plain digits under a million, then three decimals and a word.
  def tbh_number(value)
    value = value.to_f.floor
    return number_with_delimiter(value) if value < 1_000_000

    power = [ (Math.log10(value) / 3).floor - 2, TBH_SUFFIXES.size - 1 ].min
    "#{format('%.3f', value / 1000.0**(power + 2))} #{TBH_SUFFIXES[power]}"
  end

  def tbh_rate(value)
    value < 10 ? format("%.1f", value) : tbh_number(value)
  end
end
