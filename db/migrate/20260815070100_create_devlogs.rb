# frozen_string_literal: true

# A short note about work in progress. Optional, rate-limited by tracked time,
# and validated by a reviewer before it pays anything.
class CreateDevlogs < ActiveRecord::Migration[8.1]
  def change
    create_table :devlogs do |t|
      t.references :project, null: false, foreign_key: true
      # Denormalised from the project on purpose: "how long since this person's
      # last devlog" is the question the rate limit asks, and it is asked
      # across every project they have, on a page they are already waiting on.
      t.references :user, null: false, foreign_key: true

      t.text :body, null: false

      # pending / approved / rejected. Coins are paid on approval and never on
      # submission, which is what keeps standing monotonic: there is no state
      # from which a number has to be taken back.
      t.integer :status, null: false, default: 0

      # The tracked-seconds reading when this was written. The next slot opens
      # an interval past *this* number, so the rate limit is anchored to
      # evidence rather than to the clock — someone who does not code for a
      # week does not accrue a devlog for the waiting.
      t.integer :seconds_at, null: false, default: 0

      t.references :reviewer, null: true, foreign_key: { to_table: :users }
      t.datetime :reviewed_at
      # One optional line. The devlog lane is valid / not valid and a sentence,
      # not the full submission verdict flow — at roughly one item per
      # participant per seven hours, anything heavier does not get done.
      t.text :review_note

      t.timestamps
    end

    # The rate-limit query: this user's most recent devlog.
    add_index :devlogs, [ :user_id, :created_at ]
    # The reviewer lane: everything pending, oldest first.
    add_index :devlogs, [ :status, :created_at ]
  end
end
