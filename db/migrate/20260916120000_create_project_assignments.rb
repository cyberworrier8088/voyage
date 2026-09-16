# frozen_string_literal: true

# A reviewer or admin tagged on a submission. Several per submission.
class CreateProjectAssignments < ActiveRecord::Migration[8.1]
  def change
    create_table :project_assignments do |t|
      t.references :project, null: false, foreign_key: true
      t.references :reviewer, null: false, foreign_key: { to_table: :users, on_delete: :cascade }
      t.timestamps
    end

    add_index :project_assignments, [ :project_id, :reviewer_id ], unique: true
  end
end
