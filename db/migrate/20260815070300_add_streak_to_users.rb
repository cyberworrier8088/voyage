# frozen_string_literal: true

# The streak, stored rather than derived.
#
# Every other number in the progression layer is summed from a ledger on the
# spot, and this one is the exception for a reason: computing it means walking
# a run of days backwards and spending freezes as it goes, which is a write, and
# a page render must never write. It is recomputed by Streaks::Recount when the
# Hackatime cache refreshes and when an act lands, and never during a request.
class AddStreakToUsers < ActiveRecord::Migration[8.1]
  def change
    # The participant's own zone, which is what a "day" means here. Nullable
    # until something tells us: the browser can, and the Slack bot's
    # `users.info` carries a `tz`. UTC is the fallback and it is a guess, so
    # nothing should announce a streak boundary as though it were certain.
    add_column :users, :time_zone, :string

    add_column :users, :streak_days, :integer, null: false, default: 0
    # Kept forever. A run that ends is still something that happened, and the
    # record is what makes ending it survivable.
    add_column :users, :longest_streak_days, :integer, null: false, default: 0

    # One accrues a week, two is the ceiling. Spent automatically on a missed
    # day — a freeze you have to remember to click is a freeze that fails at
    # exactly the moment it was for.
    add_column :users, :streak_freezes, :integer, null: false, default: 0
    add_column :users, :streak_computed_at, :datetime
  end
end
