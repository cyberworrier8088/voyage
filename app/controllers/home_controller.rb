# frozen_string_literal: true

class HomeController < ApplicationController
  include MapCampaigns

  skip_before_action :require_authentication!, only: :show

  def show
    @reel = Project.approved.newest_first.joins(:user).where(users: { profile_public: true })
                   .where.not(users: { username: nil })
                   .includes(:user, screenshot_attachment: :blob).limit(12)
                   .select(&:screenshot_viewable?)
    @prizes = ShopItem.active.featured_first.includes(image_attachment: :blob).limit(8).select(&:pictured?)
    @voyagers = Rails.cache.fetch("landing/voyagers", expires_in: 5.minutes) do
      User.where(suspended_at: nil, onboarding_step: :done).count
    end
  end

  def overview
    @locked = submissions_locked?
    load_map_campaigns
  end

  private

  def landing? = action_name == "show"

  def sidebar_links? = !landing?

  def full_bleed? = true
end
