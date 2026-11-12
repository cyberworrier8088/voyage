# frozen_string_literal: true

class InventoryController < ApplicationController
  def show
    @held = current_user.badges.index_by(&:key)
    @entries = Badges::CATALOGUE + campaign_entries
    # Refunded orders stay listed (marked) as the buyer's spending record.
    @orders = paginate(current_user.shop_orders.newest_first.includes(shop_item: { image_attachment: AttachedMedia::DISPLAY_PRELOAD }))
    @awaiting = current_user.shop_orders.unfinished.count
    @unlocks = current_user.unlocks.order(:created_at)
  end

  private

  def campaign_entries
    campaigns = Campaign.published.or(
      Campaign.where(id: @held.keys.filter_map { |key| key[/\Acampaign_(\d+)\z/, 1] })
    )
    campaigns.order(:region_id).map(&:badge_entry)
  end
end
