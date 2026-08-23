# frozen_string_literal: true

# A suspended account keeps its history and its coins but is marked as no
# longer welcome to take part. The timestamp rather than a boolean, so the
# page can say when and an unsuspend is just setting it back to nothing.
class AddSuspendedAtToUsers < ActiveRecord::Migration[8.0]
  def change
    add_column :users, :suspended_at, :datetime
  end
end
