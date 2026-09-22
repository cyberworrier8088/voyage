# frozen_string_literal: true

class SnapshotHoursAtShip < ActiveRecord::Migration[8.1]
  def up
    create_table :ship_snapshots do |t|
      t.integer :project_id, null: false
      t.datetime :window_start_at, null: false
      t.datetime :window_end_at, null: false
      t.date :counting_start_on
      t.jsonb :links, null: false, default: []
      t.integer :tracked_seconds, null: false, default: 0
      t.integer :ai_seconds
      t.datetime :fetched_at
      t.text :fetch_error
      t.timestamps
    end
    add_index :ship_snapshots, [ :project_id, :created_at ]

    add_column :hour_reviews, :ship_snapshot_id, :bigint
    add_index :hour_reviews, :ship_snapshot_id
    add_column :hour_reviews, :corrected_at, :datetime
    add_column :hour_reviews, :corrected_by_id, :bigint
    add_column :hour_reviews, :correction_reason, :text

    # Rounds recorded before snapshots stored lifetime totals and a high-water mark; fold them into this round's own window.
    execute <<~SQL
      UPDATE hour_reviews
      SET tracked_seconds = GREATEST(tracked_seconds - previous_tracked_seconds, 0),
          ai_seconds = LEAST(GREATEST(ai_seconds - previous_ai_seconds, 0),
                             GREATEST(tracked_seconds - previous_tracked_seconds, 0))
    SQL
    remove_column :hour_reviews, :previous_tracked_seconds
    remove_column :hour_reviews, :previous_ai_seconds

    # Submissions already in the queue get a snapshot to fetch into, so they can still be approved.
    execute <<~SQL
      INSERT INTO ship_snapshots (project_id, window_start_at, window_end_at, counting_start_on, links,
                                  created_at, updated_at)
      SELECT p.id,
             COALESCE((SELECT MAX(hr.created_at) FROM hour_reviews hr
                       WHERE hr.project_id = p.id AND hr.reverted_at IS NULL),
                      COALESCE(u.hackatime_start_on,
                               (SELECT s.default_hackatime_start_on FROM settings s ORDER BY s.id LIMIT 1),
                               p.created_at::date)::timestamp),
             COALESCE(p.shipped_at, p.updated_at),
             COALESCE(u.hackatime_start_on,
                      (SELECT s.default_hackatime_start_on FROM settings s ORDER BY s.id LIMIT 1)),
             COALESCE((SELECT jsonb_agg(jsonb_build_object('name', hl.hackatime_project_name) ORDER BY hl.id)
                       FROM hackatime_links hl WHERE hl.project_id = p.id), '[]'::jsonb),
             NOW(), NOW()
      FROM projects p
      JOIN users u ON u.id = p.user_id
      WHERE p.status = 1 AND p.deleted_at IS NULL
    SQL
  end

  def down
    add_column :hour_reviews, :previous_tracked_seconds, :integer, null: false, default: 0
    add_column :hour_reviews, :previous_ai_seconds, :integer, null: false, default: 0
    remove_column :hour_reviews, :correction_reason
    remove_column :hour_reviews, :corrected_by_id
    remove_column :hour_reviews, :corrected_at
    remove_column :hour_reviews, :ship_snapshot_id
    drop_table :ship_snapshots
  end
end
