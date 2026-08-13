# frozen_string_literal: true

# Where a submission stands, and when it was last handed in.
#
# `shipped_at` is deliberately the *latest* ship rather than the first: the
# review queue is ordered by it, so a project that comes back after a rejection
# takes its place at the end of the line instead of jumping to the front of a
# queue it left days ago. The full ship history is in project_events.
class AddReviewStateToProjects < ActiveRecord::Migration[8.1]
  def up
    add_column :projects, :status, :integer, default: 0, null: false
    add_column :projects, :shipped_at, :datetime
    add_index :projects, [ :status, :shipped_at ]

    # Everything that exists predates the review panel and was handed in the
    # moment it was created, so it enters the queue rather than reverting to a
    # draft nobody knows they have to ship.
    Project.reset_column_information
    Project.update_all("status = 1, shipped_at = created_at")
  end

  def down
    remove_index :projects, [ :status, :shipped_at ]
    remove_column :projects, :shipped_at
    remove_column :projects, :status
  end
end
