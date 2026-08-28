# frozen_string_literal: true

# Which region tab the shop is priced in, in order of authority: URL param,
# then session, then the country Hack Club Auth reported. Shared by the
# category and item pages so they can't drift apart.
module ShopRegionSelection
  extend ActiveSupport::Concern

  # Unmapped countries fall back to USA pricing. Full names spelled out
  # (never %w — that once split "united kingdom" into two unmatchable words)
  # alongside two-letter codes, since Hack Club Auth sends whichever the
  # account typed.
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

  # A guess, only used when the visitor hasn't picked a region themselves.
  def region_from_address
    country = current_user.country.presence&.downcase&.squish
    return nil if country.blank?

    COUNTRY_REGIONS[country]
  end
end
