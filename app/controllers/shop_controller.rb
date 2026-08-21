# frozen_string_literal: true

# The shop. One page: the book of items on top, the shopkeeper underneath, and
# nothing hidden behind anything — the dialogue never covers the goods.
#
# The region is the lens over the whole page: prices, availability and the
# detail page all read it. It rides in the URL (so a link to an item carries
# the region it was priced in) and in the session (so coming back keeps it).
class ShopController < ApplicationController
  REGIONS = ShopItemRegion::LABELS

  # The shop owns the whole window: the book is two thirds of it and Marla is
  # the other third, and both are measured against the viewport. Inside the
  # padded column that screen starts below the column's own padding, and the
  # footer hangs underneath it, which between them push Marla's third off the
  # bottom. Same bargain the onboarding scene takes.
  def full_bleed? = true
  def footer? = false

  def show
    @region = chosen_region
    # Hidden items are still on the shelf, marked; that is what hidden means.
    # Only the soft-deleted are gone, and the default scope already hides them.
    # Shelved by what a thing is, then priced within the shelf: a shopper is
    # after a soldering iron or a laptop grant, not after everything that
    # happens to cost eleven hours.
    @items = ShopItem.order(:kind, :tier, :name).with_region_data
    @kinds = ShopItem.kinds.keys
    @script = Dialogue.scenario("shop")
                      .starring(shopkeeper: { name: "Marla", portrait: "/portraits/quill.svg" })
  end

  private

  def chosen_region
    asked = params[:region].presence_in(REGIONS.keys) ||
            session[:shop_region].presence_in(REGIONS.keys) ||
            region_from_address || "usa"
    session[:shop_region] = asked
    asked
  end

  # The address Hack Club Auth sent is a guess at the right tab, not an answer:
  # it is only used when the visitor has not picked one themselves.
  def region_from_address
    country = current_user.country.presence&.downcase
    return nil if country.blank?

    ShopController::COUNTRY_REGIONS.find { |codes, _| codes.include?(country) }&.last
  end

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
    %w[africa za nigeria ke ghana eg morocco] => "africa",
    %w[brazil br argentina ar chile cl colombia co peru pe] => "south_america"
  }.freeze
end
