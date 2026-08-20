# frozen_string_literal: true

# The standings, half-built on purpose.
#
# What a board would rank, and who would be eligible for it, is not decided.
# Until it is, this page shows the one set of numbers that is a ranking of
# nobody against anybody (your own records) and says plainly that the boards
# are not up yet. A placeholder ladder would be a fabricated ranking, which is
# the same error as inventing a reward.
class LeaderboardController < ApplicationController
  def show
    @records = {
      "Coins earned" => current_user.coins,
      "Submissions shipped" => LedgerEntry.where(user: current_user, kind: :shipped).count,
      "Approved" => LedgerEntry.where(user: current_user, kind: :approved).count,
      "Devlogs approved" => LedgerEntry.where(user: current_user, kind: :devlogged).count,
      "Longest streak" => current_user.longest_streak_days,
      "Streak now" => current_user.streak_days
    }
  end
end
