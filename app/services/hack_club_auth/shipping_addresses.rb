# frozen_string_literal: true

module HackClubAuth
  module ShippingAddresses
    def self.for_region(user, region)
      identity = Me.fetch(user.hca_access_token)
      return [] unless identity && identity["id"] == user.hca_id

      Array(identity["addresses"]).grep(Hash).select do |address|
        address["id"].present? && address["line_1"].present? &&
          ShopItemRegion.covers_country?(address["country"]) &&
          ShopItemRegion.region_for_country(address["country"]) == region
      end
    end

    def self.lines(address)
      [ address["line_1"], address["line_2"],
        [ address["city"], address["state"], address["postal_code"] ].compact_blank.join(", "),
        address["country"] ].compact_blank
    end

    def self.name(address, user)
      [ address["first_name"], address["last_name"] ].compact_blank.join(" ").presence || user.shipping_name
    end

    def self.label(address, user)
      label = lines(address).join(", ")
      recipient = name(address, user)
      recipient == user.shipping_name ? label : "#{label} (#{recipient})"
    end
  end
end
