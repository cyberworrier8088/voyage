# frozen_string_literal: true

# "I have been shown round." Written once, by the walkthrough on /home as it
# closes, however it closes: skipped and finished mean the same thing here,
# because a tour that comes back after somebody dismissed it is a tour they
# will dismiss angrily.
class ToursController < ApplicationController
  def create
    if current_user.tour_seen_at.nil?
      current_user.update!(tour_seen_at: Time.current)
      # The quest on the board that this closes. Written here rather than from
      # the last card, so skipping counts too: sitting through it is not the
      # thing being paid for, being shown round once is.
      Award.grant!(user: current_user, kind: :toured)
    end

    head :no_content
  end
end
