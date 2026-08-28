# frozen_string_literal: true

# Region is read from URL (so links to an item carry the region it was
# priced in) and session (so returning keeps it), and drives prices,
# availability, and the detail page throughout the shop.
class ShopController < ApplicationController
  include ShopRegionSelection
  REGIONS = ShopItemRegion::LABELS

  def full_bleed? = true
  def footer? = false

  def show
    @region = chosen_region
    # Computed once here rather than per-card: spendable_coins/_gems are SUMs
    # over orders, and every card asking for itself would be N+1.
    @coins_held = current_user.spendable_coins
    @gems_held = current_user.spendable_gems
    # Filtered in Ruby off the preloaded relation (not a join, which would
    # discard with_region_data's preload), so an item unavailable in this
    # region doesn't render an empty grid cell.
    # Sort: kind, then featured within kind, then tier/name — a featured
    # grant leads the grants, not the whole catalogue; gemmed items lead the
    # rest of their kind since they can't be bought with hours alone.
    @items = ShopItem.order(:kind).featured_first.gemmed_first.order(:tier, :name)
                     .with_region_data
                     .select { |item| item.region_row(@region)&.available? }
    # "All" tab: featured leads, then price ascending (using price_in so a
    # sale sorts by what it charges, name breaks ties). Gems don't lead here
    # — this tab answers "what can I afford", so gem-only items shouldn't
    # jump the coin-priced ones.
    @by_price = @items.sort_by { |item| [ item.featured? ? 0 : 1, item.price_in(@region), item.name ] }
    @kinds = ShopItem.kinds.keys
    @script = Dialogue.scenario("shop")
                      .starring(shopkeeper: { name: "Marla", portrait: "/portraits/quill.svg" })
  end
end
