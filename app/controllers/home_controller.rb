# frozen_string_literal: true

class HomeController < ApplicationController
  include MapCampaigns
  include CurrentCircuit
  include ReferralLinks

  skip_before_action :require_authentication!, only: %i[show overview]

  # The signed-out page is the most visited one, so the picks are held for a few minutes and only the
  # chosen rows are loaded per visit.
  def show
    return show_rsvp if rsvp_stage?

    reel_ids = Rails.cache.fetch("landing/reel_ids", expires_in: 5.minutes) do
      ShipSnapshot.listed.joins(project: :user).merge(User.publicly_visible)
                  .order(decided_at: :desc, id: :desc).limit(12).pluck(:id)
    end
    @reel = ShipSnapshot.where(id: reel_ids)
                        .includes({ project: :user }, screenshot_attachment: AttachedMedia::DISPLAY_PRELOAD)
                        .sort_by { |snapshot| reel_ids.index(snapshot.id) }
                        .select(&:screenshot_viewable?)
    prize_ids = Rails.cache.fetch("landing/prize_ids", expires_in: 5.minutes) do
      ShopItem.active.purchasable.with_region_data.select(&:pictured?)
              .sort_by { |item| [ -item.gem_cost, -(item.cheapest_price || 0), item.id ] }.map(&:id)
    end
    @prizes = ShopItem.live.where(id: prize_ids)
                      .includes(:shop_item_regions, :shop_sales, image_attachment: AttachedMedia::DISPLAY_PRELOAD)
                      .sort_by { |item| prize_ids.index(item.id) }
                      .select(&:pictured?)
    @voyagers = Rails.cache.fetch("landing/voyagers", expires_in: 5.minutes) do
      User.where(suspended_at: nil, onboarding_step: :done).count
    end
    @referrer = referrer_from_param
    remember_referrer(@referrer)
    @avatar_parts = Onboarding::Applicant.new(session, current_user).avatar_parts
  end

  def overview
    @locked = submissions_locked?
    load_map_campaigns
    load_map_weather
    return unless signed_in?

    load_current_circuit
    @fish_records = FishCatch.records_for(current_user)
    load_tbh_game
  end

  private

  def show_rsvp
    @rsvped = session[:rsvped]
    @avatar_parts = Avatar.normalize(Onboarding::Applicant.new(session, current_user).avatar_parts, unlocked: Avatar::ALL_UNLOCKED)
    @avatar_parts = @avatar_parts.merge(Rsvp.reward_layer => Rsvp.reward_name) unless @rsvped
    render :rsvp
  end

  def prelaunch_page? = action_name == "show"

  def landing? = action_name == "show"

  def dock_links? = !landing?

  def promo_in_band? = false

  def full_bleed? = true
end
