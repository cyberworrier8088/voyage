class AddIntegrityCheckToProjects < ActiveRecord::Migration[8.1]
  def change
    change_table :projects, bulk: true do |t|
      # 0 unchecked, 1 pending, 2 passed, 3 failed. See Project#integrity_status.
      t.integer :integrity_status, null: false, default: 0
      # The uuid Joe gave this submission. The webhook arrives keyed by it and
      # by nothing else we hold, so it is the join and it is unique.
      t.string :fraud_project_id
      t.integer :integrity_trust_score
      t.text :integrity_reason
      t.datetime :integrity_checked_at
      # When the approval was actually paid. Both stages have to have passed,
      # so the verdict alone no longer says whether anything was granted.
      t.datetime :released_at
    end

    add_index :projects, :fraud_project_id, unique: true
    add_index :projects, :integrity_status
  end
end
