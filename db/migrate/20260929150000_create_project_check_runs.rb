# frozen_string_literal: true

class CreateProjectCheckRuns < ActiveRecord::Migration[8.1]
  def change
    create_table :project_check_runs do |t|
      t.references :project, null: false, foreign_key: true, index: false
      t.references :ship_snapshot, foreign_key: true, index: { unique: true }
      t.string :repo_url
      t.string :demo_url
      t.string :commit_sha
      t.integer :status, null: false, default: 0
      t.jsonb :results, null: false, default: []
      t.text :error
      t.datetime :started_at
      t.datetime :finished_at
      t.string :overridden_keys, array: true, null: false, default: []
      t.references :overridden_by, foreign_key: { to_table: :users, on_delete: :nullify }, index: false
      t.datetime :overridden_at
      t.text :override_reason
      t.timestamps
    end
    add_index :project_check_runs, %i[project_id created_at]

    add_column :settings, :project_checks_blocking, :boolean, null: false, default: true
  end
end
