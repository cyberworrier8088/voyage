# frozen_string_literal: true

class InvitesController < ApplicationController
  include PublicProfiles
  include ReferralLinks
  include ShopRegionSelection

  throttle to: 120, within: 1.minute, with: -> { head :too_many_requests }

  def show
    @inviter = public_profile
    return unless @inviter

    remember_referrer(@inviter)

    @region = chosen_region
    @prizes = ShopItem.active.purchasable.featured_first.with_region_data.limit(8).select(&:pictured?)
  end

  private

  def redirect_to_current_name(user)
    redirect_to invite_path(user.username), status: :moved_permanently
  end

  def full_bleed? = true
end
