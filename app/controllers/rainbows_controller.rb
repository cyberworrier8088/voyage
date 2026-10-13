# frozen_string_literal: true

class RainbowsController < ApplicationController
  throttle to: 10, within: 1.minute, only: :claim, with: -> { head :too_many_requests }

  def claim
    rainbow = Rainbow.current
    return redirect_to overview_path, alert: "The rainbow has faded." unless rainbow
    return redirect_to overview_path, alert: "You're over 18, so the pot of gold isn't yours to take." unless current_user.can_earn?
    if Rainbow.found_this_week?(current_user)
      return redirect_to overview_path, alert: "You already found a pot of gold this week. Try again next week."
    end

    entry = LedgerEntry.grant!(user: current_user, kind: :rainbow_pot, source: rainbow)
    if entry
      redirect_to overview_path, notice: "You found #{entry.coins} coins in the pot of gold!"
    else
      redirect_to overview_path, alert: "You already emptied this pot of gold."
    end
  end
end
