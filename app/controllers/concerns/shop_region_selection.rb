# frozen_string_literal: true

# Which region tab the shop is priced in for this visitor. One answer, three
# sources, in order of authority: the URL (so a link carries its pricing), the
# session (so coming back keeps it), then the country Hack Club Auth guessed.
#
# Shared by the category and the item page — they were two copies that had
# already drifted apart, an item deep-link missing the address hint entirely.
module ShopRegionSelection
  extend ActiveSupport::Concern

  # Reference markets of the catalogue, plus the obvious neighbours. Anything
  # unmapped falls back to USA pricing, which is the workbook's own baseline.
  #
  # Full names are spelled out (never %w, which once split "united kingdom"
  # into two words nothing could match) beside the two-letter codes, because
  # Hack Club Auth sends whichever the account typed.
  REGION_COUNTRIES = {
    "usa" => ["usa", "us", "united states", "united states of america", "america"],
    "canada" => ["canada", "ca"],
    "india" => ["india", "in"],
    "asia" => ["singapore", "sg", "japan", "jp", "korea", "kr", "south korea",
               "philippines", "ph", "indonesia", "id", "vietnam", "vn",
               "malaysia", "my", "thailand", "th"],
    "europe" => ["germany", "de", "france", "fr", "netherlands", "nl", "sweden", "se",
                 "spain", "es", "italy", "it", "poland", "pl"],
    "uk" => ["united kingdom", "uk", "gb", "britain", "great britain",
             "england", "scotland", "wales", "northern ireland"],
    "oceania" => ["australia", "au", "new zealand", "nz"],
    "africa" => ["south africa", "za", "nigeria", "ng", "kenya", "ke",
                 "ghana", "gh", "egypt", "eg", "morocco", "ma"],
    "south_america" => ["brazil", "br", "argentina", "ar", "chile", "cl",
                        "colombia", "co", "peru", "pe", "ecuador", "ec", "uruguay", "uy"]
  }.freeze

  # The lookup the request path actually uses: one country string to one region.
  COUNTRY_REGIONS = REGION_COUNTRIES.each_with_object({}) do |(region, countries), map|
    countries.each { |country| map[country] = region }
  end.freeze

  private

  def chosen_region
    asked = params[:region].presence_in(ShopItemRegion::LABELS.keys) ||
            session[:shop_region].presence_in(ShopItemRegion::LABELS.keys) ||
            region_from_address || "usa"
    session[:shop_region] = asked
    asked
  end

  # The address Hack Club Auth sent is a guess at the right tab, not an answer:
  # it is only used when the visitor has not picked one themselves.
  def region_from_address
    country = current_user.country.presence&.downcase&.squish
    return nil if country.blank?

    COUNTRY_REGIONS[country]
  end
end
