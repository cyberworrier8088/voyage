# frozen_string_literal: true

# "I have been shown round." Written once, by the walkthrough on /home as it
# closes, however it closes: skipped and finished mean the same thing here,
# because a tour that comes back after somebody dismissed it is a tour they
# will dismiss angrily.
class ToursController < ApplicationController
  def create
    current_user.update!(tour_seen_at: Time.current) if current_user.tour_seen_at.nil?
    head :no_content
  end
end
