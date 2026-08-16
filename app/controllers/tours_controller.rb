# frozen_string_literal: true

# "I have been shown round." Written once, by the walkthrough on /home as it
# closes, however it closes: skipped and finished mean the same thing here,
# because a tour that comes back after somebody dismissed it is a tour they
# will dismiss angrily.
class ToursController < ApplicationController
  def create
    if current_user.tour_seen_at.nil?
      current_user.update!(tour_seen_at: Time.current)
      # Onboarding is not finished until somebody has been shown round, so the
      # entry for finishing it is written here rather than at the last step of
      # the form. Skipping counts: being shown round once is the act, not
      # sitting through it.
      LedgerEntry.grant!(user: current_user, kind: :onboarding_completed)
    end

    head :no_content
  end
end
