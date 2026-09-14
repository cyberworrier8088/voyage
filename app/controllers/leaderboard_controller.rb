# frozen_string_literal: true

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
