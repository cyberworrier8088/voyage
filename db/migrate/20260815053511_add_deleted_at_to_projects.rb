# frozen_string_literal: true

# Nothing in this app is ever permanently deleted. A submission an admin takes
# down is marked and kept: it leaves the participant's hands and stays in the
# admin's, so a record somebody earned something for cannot be made to have
# never existed.
#
# One nullable timestamp rather than a boolean, because "when" is the half of
# the answer an audit actually needs, and a boolean would have to be paired
# with a timestamp anyway.
class AddDeletedAtToProjects < ActiveRecord::Migration[8.1]
  def change
    add_column :projects, :deleted_at, :datetime

    # Every participant-facing query filters on this and nothing else, so it
    # leads the index. Paired with `status` because the queue reads both.
    add_index :projects, [ :deleted_at, :status ]
  end
end
