# frozen_string_literal: true

class HomeController < ApplicationController
  include MapCampaigns
  include CurrentCircuit

  skip_before_action :require_authentication!, only: :show

  def show
    @reel = ShipSnapshot.listed.joins(project: :user).merge(User.publicly_visible)
                        .order(decided_at: :desc, id: :desc)
                        .includes({ project: :user }, screenshot_attachment: AttachedMedia::DISPLAY_PRELOAD).limit(12)
                        .select(&:screenshot_viewable?)
    @prizes = ShopItem.active.purchasable.featured_first
                      .includes(:shop_item_regions, :shop_sales, image_attachment: AttachedMedia::DISPLAY_PRELOAD)
                      .limit(8).select(&:pictured?)
    @voyagers = Rails.cache.fetch("landing/voyagers", expires_in: 5.minutes) do
      User.where(suspended_at: nil, onboarding_step: :done).count
    end
  end

  def overview
    @locked = submissions_locked?
    load_map_campaigns
    load_current_circuit
    @fish_records = FishCatch.records_for(current_user)
    load_map_weather
  end

  private

  def landing? = action_name == "show"

  def sidebar_links? = !landing?

  def full_bleed? = true
end
