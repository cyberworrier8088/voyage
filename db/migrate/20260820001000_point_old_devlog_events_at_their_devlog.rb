# frozen_string_literal: true

# Devlogged entries written before the entry carried "devlog_id" have no way
# back to the devlog they describe. The review panel finds a devlog through
# that id, so those entries draw no approve or reject buttons, and a submission
# whose devlogs cannot be answered can never be decided.
#
# Matched on project and time: an entry is written straight after the devlog it
# names, so the devlog created nearest to the entry is the one it belongs to.
# Each devlog is claimed once, so two devlogs a second apart cannot both point
# at the same entry.
#
# Written with SQL rather than through the model, which refuses updates: the
# trail is append-only everywhere except here, where an entry is being finished
# rather than changed.
class PointOldDevlogEventsAtTheirDevlog < ActiveRecord::Migration[8.1]
  def up
    events = ProjectEvent.where(kind: :devlogged)
    taken = events.filter_map { |event| event.details&.dig("devlog_id") }.to_set

    events.each do |event|
      next if event.details&.dig("devlog_id").present?

      devlog = Devlog.where(project_id: event.project_id).reject { |row| taken.include?(row.id) }
                     .min_by { |row| (row.created_at - event.created_at).abs }
      next if devlog.nil?

      taken << devlog.id
      details = (event.details || {}).merge("devlog_id" => devlog.id)
      execute(<<~SQL.squish)
        UPDATE project_events SET details = #{connection.quote(details.to_json)}
        WHERE id = #{event.id}
      SQL
    end
  end

  def down
    # Nothing to undo: the entries were incomplete, not wrong.
  end
end
