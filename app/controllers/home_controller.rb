# frozen_string_literal: true

class HomeController < ApplicationController
  include MapCampaigns
  include CurrentCircuit
  include ReferralLinks

  skip_before_action :require_authentication!, only: %i[show overview]
  throttle_reads only: %i[show overview]

  def show
    return head(:not_acceptable) unless request.format.html?
    return show_rsvp if rsvp_stage?

    @referrer = referrer_from_param
    remember_referrer(@referrer)
    return unless @referrer

    @voyagers = Rails.cache.fetch("landing/voyagers", expires_in: 5.minutes) do
      User.where(suspended_at: nil, onboarding_step: :done).count
    end
  end

  def overview
    @locked = submissions_locked?
    load_map_campaigns
    load_map_weather
    return unless signed_in?

    StreakTodaySyncJob.enqueue_for(current_user) unless impersonating?
    # Some quests finish without a ledger entry (a second project, connecting Hackatime), so they're paid here.
    Quests.settle!(current_user) unless impersonating?
    load_current_circuit
    @fish_records = FishCatch.records_for(current_user)
    @fish_counts = FishCatch.counts_for(current_user)
    @arcade_records = ArcadeRun.records_for(current_user) if fairgrounds?
    @message_boats = MessageBoat.by_area if fairgrounds?
    load_tbh_game
  end

  private

  def show_rsvp
    @rsvped = session[:rsvped]
    keep = @rsvped || current_user&.custom_avatar?
    parts = keep ? Onboarding::Applicant.new(session, current_user).avatar_parts : Avatar.random
    @avatar_parts = Avatar.normalize(parts, unlocked: Avatar::ALL_UNLOCKED)
    @avatar_parts = @avatar_parts.merge(Rsvp.reward_layer => Rsvp.reward_name) unless @rsvped
    render :rsvp
  end

  def prelaunch_page? = action_name == "show"

  def landing? = action_name == "show"

  def dock_links? = !landing?

  def promo_in_band? = false

  def full_bleed? = true
end
