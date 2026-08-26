# frozen_string_literal: true

# What the adventurer is carrying: the badge grid, locked slots and all.
class InventoryController < ApplicationController
  def show
    # The catalogue is the grid, not the rows. Every badge that exists gets a
    # tile whether or not it has been earned. A grid that only shows what you
    # have is a grid that cannot tell you what is left.
    @held = current_user.badges.index_by(&:key)
    @entries = Badges::CATALOGUE
    # Refunded orders stay on the list, marked, for the same reason the admin
    # queue keeps them: the page is the buyer's record of what they spent, and
    # a receipt that quietly disappears is worse than one that says "refunded".
    @orders = paginate(current_user.shop_orders.newest_first.includes(:shop_item))
  end
end
