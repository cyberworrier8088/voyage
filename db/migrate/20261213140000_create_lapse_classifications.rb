# frozen_string_literal: true

class CreateLapseClassifications < ActiveRecord::Migration[8.1]
  def change
    create_table :lapse_classifications do |t|
      t.references :project, null: false, foreign_key: true, index: false
      t.references :classified_by, foreign_key: { to_table: :users }
      t.string :lapse_id, null: false
      t.integer :kind, null: false
      t.integer :duration_seconds, null: false, default: 0
      t.datetime :recorded_at, null: false
      t.timestamps
    end
    add_index :lapse_classifications, [ :project_id, :lapse_id ], unique: true
    add_index :lapse_classifications, [ :project_id, :recorded_at ]

    add_column :ship_snapshots, :art_seconds, :integer
    add_column :ship_snapshots, :lapse_seconds, :integer
    add_column :ship_snapshots, :art_overlap_seconds, :integer
    add_column :hour_reviews, :art_seconds, :integer, null: false, default: 0
    add_column :devlog_drafts, :lapse_kinds, :jsonb, null: false, default: {}
  end
end
