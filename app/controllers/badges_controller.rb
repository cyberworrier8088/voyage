# frozen_string_literal: true

class BadgesController < ApplicationController
  before_action :set_badge

  def pin
    if @badge.pin!
      redirect_to badge_detail_path, status: :see_other
    else
      redirect_to badge_detail_path, status: :see_other,
                  alert: "You can show off #{Badge::PIN_LIMIT} at a time. Unpin one first."
    end
  end

  def unpin
    @badge.unpin!
    redirect_to badge_detail_path, status: :see_other
  end

  private

  def badge_detail_path = inventory_path(anchor: "badge-#{@badge.key}")

  # Scoped through `current_user`: the entire authorization story here is that a badge is simply not found.
  def set_badge = @badge = current_user.badges.find(params[:id])
end
