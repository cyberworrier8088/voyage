# frozen_string_literal: true

# Leaderboards aren't designed yet (ranking criteria/eligibility undecided),
# so this shows only personal records rather than a fabricated ranking.
class LeaderboardController < ApplicationController
  def show
    @records = {
      "Coins earned" => current_user.coins,
      "Submissions shipped" => LedgerEntry.where(user: current_user, kind: :shipped).count,
      "Approved" => LedgerEntry.where(user: current_user, kind: :approved).count -
                    LedgerEntry.where(user: current_user, kind: :approval_reversed).count,
      "Devlogs approved" => LedgerEntry.where(user: current_user, kind: :devlogged).count,
      "Longest streak" => current_user.longest_streak_days,
      "Streak now" => current_user.streak_days
    }
  end
end
