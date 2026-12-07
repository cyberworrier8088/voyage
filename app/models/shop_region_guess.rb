# frozen_string_literal: true

module ShopRegionGuess
  # Cloudflare sends XX for an unknown country and T1 for Tor.
  UNKNOWN_COUNTRIES = %w[XX T1].freeze

  def self.from_country_code(code)
    code = code.to_s.strip
    return if code.blank? || code.upcase.in?(UNKNOWN_COUNTRIES)

    ShopItemRegion::COUNTRY_REGIONS[code.downcase]
  end

  # Timezone name => region key, for the browser to look up its own timezone when no country header is sent.
  def self.zones
    @zones ||= TZInfo::Country.all.each_with_object({}) do |country, map|
      region = ShopItemRegion::COUNTRY_REGIONS[country.code.downcase] or next
      country.zone_identifiers.each { |zone| map[zone] = region }
    end.freeze
  end
end
