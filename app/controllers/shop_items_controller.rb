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
    @unit_gems = @item.gem_cost
    @sale = @item.active_sale

    # The most they can buy is what is on the category and what they can afford,
    # whichever is smaller. A missing or zero price means nobody can buy it
    # here (a mispriced region must never read as a free one). The server
    # checks both again at the till.
    @max_quantity = if @unit_coins.to_i < 1 || !@item.active?
      0
    else
      # Gems join the same "whichever is smallest" list rather than getting a
      # branch of their own. An item asking for none is not a limit, so it
      # contributes infinity instead of dividing by zero.
      [ @item.unlimited_stock? ? Float::INFINITY : @item.stock,
        current_user.spendable_coins / @unit_coins,
        @unit_gems.zero? ? Float::INFINITY : current_user.spendable_gems / @unit_gems ].min
    end
    @blockers = @max_quantity.zero? ? blockers : []
  end

  private

  # Which of the limits is actually at zero, as separate answers rather than
  # one "coins or stock" sentence. They are different problems: an empty case
  # is the shop's and a short balance is the shopper's, and a sentence that
  # says it might be either helps with neither. More than one can be true at
  # once, and then the page says both.
  def blockers
    reasons = []
    reasons << :stock unless @item.in_stock?(1)
    reasons << :coins if @unit_coins.to_i >= 1 && current_user.spendable_coins < @unit_coins
    reasons << :gems if @unit_gems.positive? && current_user.spendable_gems < @unit_gems
    reasons
  end
end
