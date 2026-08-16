# frozen_string_literal: true

# The three numbers the progression layer is tuned by, and the date it ends.
#
# All four are on `settings` and none of them are constants in the code,
# because every one of them is going to be wrong on the first round and the
# person who finds out is an organiser at 2am, not whoever can deploy.
class AddProgressionSettings < ActiveRecord::Migration[8.1]
  def change
    # The end date. Nullable, and every surface that reads it has to render
    # cleanly when it is nil: an end date nobody has decided is not the same as
    # a program that has already ended, and a countdown to a date we invented
    # is the same error as inventing a reward.
    add_column :settings, :program_ends_on, :date

    # How much tracked time has to accrue before the next devlog slot opens.
    # A rate limit and not a reward: more hours never mean more coins, only
    # that the next slot arrives sooner.
    add_column :settings, :devlog_interval_seconds, :integer,
               null: false, default: 25_200 # 7 hours

    # What makes a day count towards a streak. Low on purpose and binary above
    # it. Fifteen minutes is worth exactly what ten hours is worth, so there
    # is nothing to gain from padding, which is the whole reason a streak is
    # safe to derive from seconds when standing is not.
    add_column :settings, :streak_threshold_seconds, :integer,
               null: false, default: 900 # 15 minutes
  end
end
