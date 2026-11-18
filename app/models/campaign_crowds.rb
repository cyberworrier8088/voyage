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

  # The next unfinished step on the member's own route. Someone with no path yet whose next step is a
  # path step is standing at the fork, counted under the campaign rather than any step.
  POSITIONS_SQL = <<~SQL.squish
    SELECT e.id AS enrollment_id, e.campaign_id, e.user_id,
           e.status = :completed AS finished,
           (u.username IS NOT NULL AND u.username <> '') AS visible,
           CASE WHEN e.status = :completed THEN NULL
                WHEN e.campaign_path_id IS NULL AND next_step.campaign_path_id IS NOT NULL THEN NULL
                ELSE next_step.id END AS step_id,
           (e.status <> :completed AND e.campaign_path_id IS NULL AND next_step.campaign_path_id IS NOT NULL) AS at_fork
    FROM campaign_enrollments e
    JOIN users u ON u.id = e.user_id
    LEFT JOIN LATERAL (
      SELECT s.id, s.campaign_path_id FROM campaign_steps s
      WHERE s.campaign_id = e.campaign_id
        AND (s.campaign_path_id IS NULL OR e.campaign_path_id IS NULL OR s.campaign_path_id = e.campaign_path_id)
        AND NOT EXISTS (SELECT 1 FROM campaign_step_completions c
                        WHERE c.campaign_enrollment_id = e.id AND c.campaign_step_id = s.id)
      ORDER BY s.position LIMIT 1
    ) next_step ON TRUE
    WHERE e.campaign_id IN (:ids) AND (CAST(:except AS bigint) IS NULL OR e.user_id <> :except)
  SQL

  # `except` leaves out the viewer, so a crowd only ever counts other people.
  def self.for(campaign_ids, except: nil) = new(campaign_ids, except)

  def initialize(campaign_ids, except = nil)
    @campaign_ids = campaign_ids
    @except = except
  end

  def on_step(step) = crowds.fetch([ :step, step.id ], EMPTY)

  def finished(campaign) = crowds.fetch([ :finished, campaign.id ], EMPTY)

  def at_fork(campaign) = crowds.fetch([ :fork, campaign.id ], EMPTY)

  private

  attr_reader :campaign_ids, :except

  def crowds
    @crowds ||= campaign_ids.empty? ? {} : build
  end

  def build
    rows = ActiveRecord::Base.with_connection { |connection| connection.select_all(ranked_sql).to_a }
    users = User.where(id: rows.select { |row| row["shown"] }.map { |row| row["user_id"] })
                .includes(avatar_attachment: :blob).index_by(&:id)

    rows.group_by do |row|
      if row["finished"] then [ :finished, row["campaign_id"] ]
      elsif row["at_fork"] then [ :fork, row["campaign_id"] ]
      else [ :step, row["step_id"] ]
      end
    end
        .transform_values do |group|
          shown = group.select { |row| row["shown"] }.sort_by { |row| row["enrollment_id"] }
          Crowd.new(users: shown.filter_map { |row| users[row["user_id"]] }, count: group.first["total"])
        end
  end

  # One row per shown user plus one row per otherwise-empty group, so every group carries its total.
  def ranked_sql
    positions = ActiveRecord::Base.sanitize_sql_array(
      [ POSITIONS_SQL, { completed: CampaignEnrollment.statuses[:completed], ids: campaign_ids, except: except } ]
    )
    <<~SQL.squish
      SELECT * FROM (
        SELECT enrollment_id, campaign_id, user_id, finished, at_fork, step_id,
               COUNT(*) OVER (PARTITION BY finished, at_fork, campaign_id, step_id) AS total,
               ROW_NUMBER() OVER (PARTITION BY finished, at_fork, campaign_id, step_id ORDER BY visible DESC, enrollment_id) AS rank,
               visible AND ROW_NUMBER() OVER (PARTITION BY finished, at_fork, campaign_id, step_id, visible
                                              ORDER BY enrollment_id) <= #{SHOWN} AS shown
        FROM (#{positions}) positions
        WHERE finished OR at_fork OR step_id IS NOT NULL
      ) ranked
      WHERE shown OR rank = 1
    SQL
  end
end
