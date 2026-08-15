# frozen_string_literal: true

# One row per day a participant did something. The streak is computed from
# these and nothing else.
#
# A day and not a timestamp, and the day is the *participant's* — a UTC day
# boundary breaks a streak at 3am for half the world, which is both wrong and
# the kind of wrong that reads as the program cheating you.
class CreateActivityDays < ActiveRecord::Migration[8.1]
  def change
    create_table :activity_days do |t|
      t.references :user, null: false, foreign_key: true

      # The participant's local date. A `date` and not a `datetime`: there is
      # no time of day here, and storing one would invite a comparison in the
      # wrong zone.
      t.date :on, null: false

      # Tracked seconds for that day. Kept even when it is under the threshold,
      # so lowering the threshold later re-qualifies days that already
      # happened rather than losing them.
      t.integer :seconds, null: false, default: 0

      #   tracked  Hackatime says they were working
      #   act      they shipped, or wrote a devlog, or answered a reviewer.
      #            Shipping from a phone must not break a run.
      #   frozen   a freeze was spent to cover a day they missed
      t.integer :source, null: false, default: 0

      t.timestamps
    end

    # One row per user per day, enforced by the database: the refresher is
    # idempotent by upserting against this.
    add_index :activity_days, [ :user_id, :on ], unique: true
  end
end
