# frozen_string_literal: true

# The ledger. One row per thing somebody earned, appended and never altered.
#
# Counter columns on `users` would have been fewer joins and no table, and they
# would also have been a number with no history: "why is my standing 240" would
# have no answer, a mistake would be unfindable, and the activity feed and the
# audit trail would each need building separately. This is the same shape
# `project_events` already uses for the same reasons.
class CreateAwards < ActiveRecord::Migration[8.1]
  def change
    create_table :awards do |t|
      t.references :user, null: false, foreign_key: true

      # What happened. An integer enum rather than a string, matching
      # ProjectEvent#kind.
      t.integer :kind, null: false

      # Standing. Only ever positive — a correction is a new row explaining
      # itself, never a negative one that makes a total go backwards, because
      # a number that can drop is a number nothing can safely celebrate.
      t.integer :coins, null: false, default: 0

      # Which of the four this fed, and by how much. Null for an award that is
      # coins alone.
      t.string :ability
      t.integer :ability_points, null: false, default: 0

      # What it was for. Polymorphic and nullable: a ship points at a project,
      # an admin grant points at nothing, and onboarding points at nothing
      # either. Nothing is ever permanently deleted, so a source that exists
      # when the row is written still exists when it is read.
      t.references :source, polymorphic: true, null: true

      # Who granted it, when a person did. Null for everything the program
      # awarded on its own, which is nearly all of it — and the distinction is
      # the point: an unattributed row is the system's, not a quiet admin's.
      t.references :actor, null: true, foreign_key: { to_table: :users }

      # Required for an admin grant and validated there. A number handed out
      # with no explanation reads as arbitrary to the person who got it, which
      # is the opposite of what a grant is for.
      t.text :reason

      t.timestamps
    end

    # The two queries this table exists to answer: what is my standing (sum
    # over a user) and what have I earned lately (the same, ordered).
    add_index :awards, [ :user_id, :created_at ]
    # Idempotence for the once-only awards: "has this user already been paid
    # for this exact thing" is asked before every write.
    add_index :awards, [ :user_id, :kind, :source_type, :source_id ],
              name: "index_awards_on_user_kind_and_source"
  end
end
