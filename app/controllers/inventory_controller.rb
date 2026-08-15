# frozen_string_literal: true

# What the adventurer is carrying: the badge grid, sealed slots and all.
class InventoryController < ApplicationController
  def show
    # The catalogue is the grid, not the rows. Every badge that exists gets a
    # tile whether or not it has been earned — a grid that only shows what you
    # have is a grid that cannot tell you what is left.
    @held = current_user.badges.index_by(&:key)
    @entries = Badges::CATALOGUE
    @pinned = current_user.badges.pinned
  end
end
