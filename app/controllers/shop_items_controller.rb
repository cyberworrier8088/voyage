# frozen_string_literal: true

class ShopItemsController < ApplicationController
  include ShopRegionSelection

  skip_before_action :require_authentication!
  throttle_reads

  def show
    @item = viewable_items.includes(shop_item_options: :shop_option_values).find(params[:id])
    @region = chosen_region
    @home_region = current_user ? current_user.home_region : ShopItemRegion.region_for_country(nil)
    @row = @item.region_row(@region)
    @unit_coins = @item.price_in(@region)
    @unit_gems = @item.gem_cost
    @sale = @item.active_sale

    # A missing/zero price means unbuyable here, not free.
    @max_quantity = if !signed_in?
      0
    elsif @item.tutorial_reward?
      !@item.active? || current_user.spendable_coins < @unit_coins.to_i ? 0 : 1
    elsif @unit_coins.to_i < 1 || !@item.active?
      0
    else
      # An item requiring no gems contributes infinity here instead of dividing by zero.
      [ @item.unlimited_stock? ? Float::INFINITY : @item.stock,
        current_user.spendable_coins / @unit_coins,
        @unit_gems.zero? ? Float::INFINITY : current_user.spendable_gems / @unit_gems ].min
    end
    @blockers = signed_in? && @max_quantity.zero? ? blockers : []
  end

  def checkout_addresses
    return head :unauthorized unless signed_in?

    item = viewable_items.find(params[:id])
    return head :unprocessable_content if item.tutorial_reward?

    region = chosen_region
    addresses = HackClubAuth::ShippingAddresses.for_region(current_user, region)
    response.headers["Cache-Control"] = "no-store"
    render partial: "shop_items/checkout_shipping", locals: {
      item: item, region: region, home_region: current_user.home_region, shipping_addresses: addresses
    }
  end

  private

  # Fulfillers still need hidden items: a campaign reward order links here from the fulfilment view.
  def viewable_items = current_user&.can_fulfil? ? ShopItem.all : ShopItem.listed_for(current_user)

  def blockers
    reasons = []
    reasons << :stock unless @item.in_stock?(1)
    reasons << :coins if @unit_coins.to_i >= 1 && current_user.spendable_coins < @unit_coins
    reasons << :gems if @unit_gems.positive? && current_user.spendable_gems < @unit_gems
    reasons
  end
end
