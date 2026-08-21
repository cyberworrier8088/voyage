# frozen_string_literal: true

# The till: one item, priced for the region the shopper arrived from, with the
# confirmation in front of the money. Nothing here spends anything; the POST
# to ShopOrdersController does, and it re-checks everything this page shows.
class ShopItemsController < ApplicationController
  def show
    @item = ShopItem.find(params[:id])
    @region = params[:region].presence_in(ShopItemRegion::LABELS.keys) ||
              session[:shop_region].presence_in(ShopItemRegion::LABELS.keys) || "usa"
    @row = @item.region_row(@region)
    @unit_coins = @item.price_in(@region)
    @sale = @item.active_sale

    # The most they can buy is what is on the shelf and what they can afford,
    # whichever is smaller. The server checks both again at the till.
    @max_quantity = if @unit_coins.nil? || !@item.active?
      0
    else
      [ @item.unlimited_stock? ? Float::INFINITY : @item.stock,
        current_user.spendable_coins / @unit_coins ].min
    end
  end
end
