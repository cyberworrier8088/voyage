# frozen_string_literal: true

# The till: one item, priced for the region the shopper arrived from, with the
# confirmation in front of the money. Nothing here spends anything; the POST
# to ShopOrdersController does, and it re-checks everything this page shows.
class ShopItemsController < ApplicationController
  include ShopRegionSelection

  def show
    # Options *and* their values preloaded: the till draws one select per
    # option, and each was fetching its own values.
    @item = ShopItem.includes(shop_item_options: :shop_option_values).find(params[:id])
    # One region answer for the whole shop: URL, then session, then the
    # address hint (which a deep link here used to skip).
    @region = chosen_region
    @row = @item.region_row(@region)
    @unit_coins = @item.price_in(@region)
    @sale = @item.active_sale

    # The most they can buy is what is on the shelf and what they can afford,
    # whichever is smaller. A missing or zero price means nobody can buy it
    # here (a mispriced region must never read as a free one). The server
    # checks both again at the till.
    @max_quantity = if @unit_coins.to_i < 1 || !@item.active?
      0
    else
      [ @item.unlimited_stock? ? Float::INFINITY : @item.stock,
        current_user.spendable_coins / @unit_coins ].min
    end
  end
end
