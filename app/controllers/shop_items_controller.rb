# frozen_string_literal: true

class ShopItemsController < ApplicationController
  include ShopRegionSelection

  def show
    @item = ShopItem.includes(shop_item_options: :shop_option_values).find(params[:id])
    @region = chosen_region
    @home_region = ShopItemRegion.region_for_country(current_user.country)
    @row = @item.region_row(@region)
    @unit_coins = @item.price_in(@region)
    @unit_gems = @item.gem_cost
    @sale = @item.active_sale

    # A missing/zero price means unbuyable here, not free.
    @max_quantity = if @unit_coins.to_i < 1 || !@item.active?
      0
    else
      # An item requiring no gems contributes infinity here instead of dividing by zero.
      [ @item.unlimited_stock? ? Float::INFINITY : @item.stock,
        current_user.spendable_coins / @unit_coins,
        @unit_gems.zero? ? Float::INFINITY : current_user.spendable_gems / @unit_gems ].min
    end
    @blockers = @max_quantity.zero? ? blockers : []
  end

  private

  def blockers
    reasons = []
    reasons << :stock unless @item.in_stock?(1)
    reasons << :coins if @unit_coins.to_i >= 1 && current_user.spendable_coins < @unit_coins
    reasons << :gems if @unit_gems.positive? && current_user.spendable_gems < @unit_gems
    reasons
  end
end
