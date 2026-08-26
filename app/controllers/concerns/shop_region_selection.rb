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
  COUNTRY_REGIONS = {
    %w[usa us] => "usa",
    %w[canada ca] => "canada",
    %w[india in] => "india",
    %w[singapore sg japan jp korea kr philippines ph indonesia id vietnam vn malaysia my thailand th] => "asia",
    %w[germany de france fr netherlands nl sweden se spain es italy it poland pl] => "europe",
    %w[united kingdom uk gb britain] => "uk",
    %w[australia au zealand nz] => "oceania",
    %w[africa za nigeria ke ghana eg morocco] => "africa"
  }.freeze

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
    country = current_user.country.presence&.downcase
    return nil if country.blank?

    COUNTRY_REGIONS.find { |codes, _| codes.include?(country) }&.last
  end
end
