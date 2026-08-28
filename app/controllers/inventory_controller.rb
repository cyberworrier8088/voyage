# frozen_string_literal: true

# What the adventurer is carrying: the badge grid, locked slots and all.
class InventoryController < ApplicationController
  def show
    # Grid shows every badge in the catalogue, earned or not, so it can show what's left too.
    @held = current_user.badges.index_by(&:key)
    @entries = Badges::CATALOGUE
    # Refunded orders stay listed (marked) as the buyer's spending record.
    @orders = paginate(current_user.shop_orders.newest_first.includes(:shop_item))
  end
end
