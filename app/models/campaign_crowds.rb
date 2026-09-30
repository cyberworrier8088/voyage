# frozen_string_literal: true

# How many people stand on each step of the given campaigns, how many finished, and the first few
# visible users of each, counted in SQL so a map page never loads every enrollment.
class CampaignCrowds
  SHOWN = 5

  Crowd = Data.define(:users, :count) do
    def any? = count.positive?
    def size = count
  end

  EMPTY = Crowd.new(users: [], count: 0)

  POSITIONS_SQL = <<~SQL.squish
    SELECT e.id AS enrollment_id, e.campaign_id, e.user_id,
           e.status = :completed AS finished,
           (u.username IS NOT NULL AND u.username <> '') AS visible,
           CASE WHEN e.status = :completed THEN NULL ELSE (
             SELECT s.id FROM campaign_steps s
             WHERE s.campaign_id = e.campaign_id
               AND NOT EXISTS (SELECT 1 FROM campaign_step_completions c
                               WHERE c.campaign_enrollment_id = e.id AND c.campaign_step_id = s.id)
             ORDER BY s.position LIMIT 1
           ) END AS step_id
    FROM campaign_enrollments e
    JOIN users u ON u.id = e.user_id
    WHERE e.campaign_id IN (:ids)
  SQL

  def self.for(campaign_ids) = new(campaign_ids)

  def initialize(campaign_ids)
    @campaign_ids = campaign_ids
  end

  def on_step(step) = crowds.fetch([ :step, step.id ], EMPTY)

  def finished(campaign) = crowds.fetch([ :finished, campaign.id ], EMPTY)

  private

  attr_reader :campaign_ids

  def crowds
    @crowds ||= campaign_ids.empty? ? {} : build
  end

  def build
    rows = ActiveRecord::Base.with_connection { |connection| connection.select_all(ranked_sql).to_a }
    users = User.where(id: rows.select { |row| row["shown"] }.map { |row| row["user_id"] })
                .includes(avatar_attachment: :blob).index_by(&:id)

    rows.group_by { |row| row["finished"] ? [ :finished, row["campaign_id"] ] : [ :step, row["step_id"] ] }
        .transform_values do |group|
          shown = group.select { |row| row["shown"] }.sort_by { |row| row["enrollment_id"] }
          Crowd.new(users: shown.filter_map { |row| users[row["user_id"]] }, count: group.first["total"])
        end
  end

  # One row per shown user plus one row per otherwise-empty group, so every group carries its total.
  def ranked_sql
    positions = ActiveRecord::Base.sanitize_sql_array(
      [ POSITIONS_SQL, { completed: CampaignEnrollment.statuses[:completed], ids: campaign_ids } ]
    )
    <<~SQL.squish
      SELECT * FROM (
        SELECT enrollment_id, campaign_id, user_id, finished, step_id,
               COUNT(*) OVER (PARTITION BY finished, campaign_id, step_id) AS total,
               ROW_NUMBER() OVER (PARTITION BY finished, campaign_id, step_id ORDER BY visible DESC, enrollment_id) AS rank,
               visible AND ROW_NUMBER() OVER (PARTITION BY finished, campaign_id, step_id, visible
                                              ORDER BY enrollment_id) <= #{SHOWN} AS shown
        FROM (#{positions}) positions
        WHERE finished OR step_id IS NOT NULL
      ) ranked
      WHERE shown OR rank = 1
    SQL
  end
end
