# frozen_string_literal: true

# What the adventurer is carrying: the badge grid, locked slots and all.
class InventoryController < ApplicationController
  def show
    # Grid shows every badge in the catalogue, earned or not, so it can show what's left too.
    @held = current_user.badges.index_by(&:key)
    @entries = Badges::CATALOGUE + campaign_entries
    # Refunded orders stay listed (marked) as the buyer's spending record.
    @orders = paginate(current_user.shop_orders.newest_first.includes(:shop_item))
  end

  private

  # Published campaigns' badges show as slots to earn; a held badge from a
  # since-unpublished campaign stays visible rather than vanishing from the
  # grid.
  def campaign_entries
    campaigns = Campaign.published.or(
      Campaign.where(id: @held.keys.filter_map { |key| key[/\Acampaign_(\d+)\z/, 1] })
    )
    campaigns.order(:region_id).map(&:badge_entry)
  end
end
