# frozen_string_literal: true

class RainbowsController < ApplicationController
  skip_before_action :require_authentication!, only: :claim
  throttle to: 10, within: 1.minute, only: :claim, with: -> { head :too_many_requests }

  def claim
    return redirect_to overview_path, alert: "Sign up to collect the pot of gold." unless signed_in?

    if Setting.current.program_over?
      return redirect_to overview_path, alert: "The program has ended. You can't collect the pot of gold anymore."
    end

    rainbow = Rainbow.current
    return redirect_to overview_path, alert: "The rainbow has faded." unless rainbow
    return redirect_to overview_path, alert: "You're over 18, so the pot of gold isn't yours to take." unless current_user.can_earn?
    if Rainbow.found_this_week?(current_user)
      return redirect_to overview_path, alert: "You already found a pot of gold this week. Try again next week."
    end

    entry = LedgerEntry.grant!(user: current_user, kind: :rainbow_pot, source: rainbow)
    if entry
      Campaigns::Progress.record!(user: current_user, kind: :find_rainbow_pot, subject: rainbow)
      redirect_to overview_path, notice: "You found #{entry.coins} coins in the pot of gold!"
    else
      redirect_to overview_path, alert: "You already emptied this pot of gold."
    end
  end
end
