# frozen_string_literal: true

class AddVerdictAndContentToShipSnapshots < ActiveRecord::Migration[8.1]
  PENDING, APPROVED, REJECTED, REVERTED = 0, 1, 2, 3
  SHIP_KINDS = [ 0, 1 ].freeze # shipped, reshipped
  VERDICT_KINDS = { 4 => APPROVED, 3 => REJECTED }.freeze # approved, rejected
  REVERTED_KIND = 13

  def up
    add_column :ship_snapshots, :verdict, :integer, null: false, default: PENDING
    add_column :ship_snapshots, :decided_at, :datetime
    add_column :ship_snapshots, :title, :string
    add_column :ship_snapshots, :description, :text
    add_column :ship_snapshots, :repo_url, :string
    add_column :ship_snapshots, :demo_url, :string
    add_index :ship_snapshots, [ :verdict, :project_id ]

    backfill
  end

  def down
    execute "DELETE FROM active_storage_attachments WHERE record_type = 'ShipSnapshot'"
    remove_index :ship_snapshots, [ :verdict, :project_id ]
    remove_columns :ship_snapshots, :verdict, :decided_at, :title, :description, :repo_url, :demo_url
  end

  private

  # Snapshots only exist from 2026-09-22 on, so older ships get one here. Every ship made since
  # has one, so a project's snapshots always match its newest ship events, in order.
  def backfill
    projects = select_all(<<~SQL).to_a
      SELECT p.id, p.title, p.description, p.repo_url, p.demo_url, p.created_at
      FROM projects p
      WHERE EXISTS (SELECT 1 FROM project_events e WHERE e.project_id = p.id AND e.kind IN (0, 1))
    SQL

    projects.each do |project|
      ships = ships_for(project["id"])
      snapshot_ids = select_values(<<~SQL)
        SELECT id FROM ship_snapshots WHERE project_id = #{project["id"].to_i} ORDER BY created_at, id
      SQL
      missing = ships.size - snapshot_ids.size
      next if missing.negative?

      ships.zip([ nil ] * missing + snapshot_ids).each do |ship, snapshot_id|
        update_snapshot(snapshot_id || insert_snapshot(project, ship), project, ship)
      end
    end

    execute <<~SQL
      INSERT INTO active_storage_attachments (name, record_type, record_id, blob_id, created_at)
      SELECT 'screenshot', 'ShipSnapshot', s.id, a.blob_id, NOW()
      FROM ship_snapshots s
      JOIN active_storage_attachments a
        ON a.record_type = 'Project' AND a.record_id = s.project_id AND a.name = 'screenshot'
    SQL
  end

  def ships_for(project_id)
    events = select_all(<<~SQL).to_a
      SELECT kind, created_at FROM project_events
      WHERE project_id = #{project_id.to_i} AND kind IN (0, 1, 3, 4, 13)
      ORDER BY created_at, id
    SQL

    ships = []
    events.each do |event|
      kind = event["kind"].to_i
      if SHIP_KINDS.include?(kind)
        ships << { shipped_at: event["created_at"], verdict: PENDING, decided_at: nil,
                   window_start_at: ships.last&.dig(:decided_at) || ships.last&.dig(:shipped_at) }
      elsif VERDICT_KINDS.key?(kind)
        ship = ships.last
        next if ship.nil? || ship[:verdict] != PENDING

        ship.merge!(verdict: VERDICT_KINDS[kind], decided_at: event["created_at"])
      elsif kind == REVERTED_KIND
        ships.reverse_each.find { |ship| ship[:verdict] == APPROVED }&.merge!(verdict: REVERTED)
      end
    end
    ships
  end

  def insert_snapshot(project, ship)
    start = ship[:window_start_at] || project["created_at"]
    select_value(<<~SQL)
      INSERT INTO ship_snapshots (project_id, window_start_at, window_end_at, links, tracked_seconds,
                                  created_at, updated_at)
      VALUES (#{project["id"].to_i}, #{sql(start)}, #{sql(ship[:shipped_at])}, '[]'::jsonb, 0,
              #{sql(ship[:shipped_at])}, NOW())
      RETURNING id
    SQL
  end

  def update_snapshot(snapshot_id, project, ship)
    execute <<~SQL
      UPDATE ship_snapshots
      SET verdict = #{ship[:verdict]}, decided_at = #{sql(ship[:decided_at])},
          title = #{sql(project["title"])}, description = #{sql(project["description"])},
          repo_url = #{sql(project["repo_url"])}, demo_url = #{sql(project["demo_url"])}
      WHERE id = #{snapshot_id.to_i}
    SQL
  end

  # Migration#quote goes through method_missing, which treats its argument as a table name and turns nil into ''.
  def sql(value) = connection.quote(value)
end
