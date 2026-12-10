# frozen_string_literal: true

class RainbowsController < ApplicationController
  skip_before_action :require_authentication!, only: :claim
  throttle to: 10, within: 1.minute, only: :claim, with: -> { head :too_many_requests }

  # The dark theme shows a shooting star and a fallen star in place of the rainbow and its pot.
  MESSAGES = {
    "day" => {
      sign_up: "Sign up to collect the pot of gold.",
      over: "The program has ended. You can't collect the pot of gold anymore.",
      faded: "The rainbow has faded.",
      too_old: "You're over 18, so the pot of gold isn't yours to take.",
      this_week: "You already found a pot of gold this week. Try again next week.",
      found: "You found %{coins} coins in the pot of gold!",
      emptied: "You already emptied this pot of gold."
    },
    "night" => {
      sign_up: "Sign up to collect the fallen star's coins.",
      over: "The program has ended. You can't collect the fallen star's coins anymore.",
      faded: "The shooting star has faded.",
      too_old: "You're over 18, so the fallen star's coins aren't yours to take.",
      this_week: "You already found a fallen star this week. Try again next week.",
      found: "You found %{coins} coins in the fallen star!",
      emptied: "You already emptied this fallen star."
    }
  }.freeze

  def claim
    return redirect_to overview_path, alert: message(:sign_up) unless signed_in?
    return redirect_to overview_path, alert: message(:over) if Setting.current.program_over?

    rainbow = Rainbow.current
    return redirect_to overview_path, alert: message(:faded) unless rainbow
    return redirect_to overview_path, alert: message(:too_old) unless current_user.can_earn?
    return redirect_to overview_path, alert: message(:this_week) if Rainbow.found_this_week?(current_user)

    entry = LedgerEntry.grant!(user: current_user, kind: :rainbow_pot, source: rainbow)
    if entry
      Campaigns::Progress.record!(user: current_user, kind: :find_rainbow_pot, subject: rainbow)
      redirect_to overview_path, notice: format(message(:found), coins: entry.coins)
    else
      redirect_to overview_path, alert: message(:emptied)
    end
  end

  private

  def message(key) = MESSAGES.fetch(params[:sky] == "night" ? "night" : "day").fetch(key)
end
