class AddFlaggedAtToProjects < ActiveRecord::Migration[8.1]
  def change
    # Set when a reviewer escalates a submission to an admin. It leaves the
    # standard queue while this is present, so the index is on the pair the
    # queue actually filters by.
    add_column :projects, :flagged_at, :datetime
    add_index :projects, [ :status, :flagged_at ]
  end
end
