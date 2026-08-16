# frozen_string_literal: true

# Choosing which badges to show off. That is the whole controller: badges are
# earned by a pass over the ledger and nothing here grants one.
class BadgesController < ApplicationController
  before_action :set_badge

  def pin
    if @badge.pin!
      redirect_to inventory_path, status: :see_other
    else
      redirect_to inventory_path, status: :see_other,
                  alert: "You can show off #{Badge::PIN_LIMIT} at a time. Unpin one first."
    end
  end

  def unpin
    @badge.unpin!
    redirect_to inventory_path, status: :see_other
  end

  private

  # Scoped through `current_user`, which is the entire authorization story:
  # somebody else's badge is simply not found.
  def set_badge = @badge = current_user.badges.find(params[:id])
end
