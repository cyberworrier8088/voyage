# frozen_string_literal: true

# Region is read from URL, then session, and drives prices and availability throughout the shop.
class ShopController < ApplicationController
  include ShopRegionSelection
  REGIONS = ShopItemRegion::LABELS

  def full_bleed? = true
  def footer? = false

  def show
    @region = chosen_region
    @coins_held = current_user.spendable_coins
    @gems_held = current_user.spendable_gems
    @items = ShopItem.listed_for(current_user).order(:kind).featured_first.gemmed_first.order(:tier, :name)
                     .with_region_data
                     .select { |item| item.region_row(@region)&.available? }
    @by_price = @items.sort_by { |item| [ item.featured? ? 0 : 1, item.price_in(@region), item.name ] }
    @kinds = ShopItem.kinds.keys
    @script = Dialogue.scenario("shop")
                      .starring(shopkeeper: { name: "Annie", portrait: "/portraits/quill.svg" })
  end
end
