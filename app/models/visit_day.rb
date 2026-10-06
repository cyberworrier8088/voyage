# frozen_string_literal: true

class VisitDay < ApplicationRecord
  belongs_to :user

  def self.record!(user, on: user.today)
    insert_all([ { user_id: user.id, on: on, created_at: Time.current } ],
               unique_by: %i[user_id on])
  end

  # Visits were not recorded before this table existed, so past days come from things only a signed-in
  # user can create. Insert-only: safe to re-run.
  BACKFILL_SOURCES = [
    "SELECT id, created_at FROM users",
    "SELECT user_id, created_at FROM activity_days WHERE source = 1",
    "SELECT user_id, created_at FROM devlogs",
    "SELECT user_id, created_at FROM projects",
    "SELECT author_id, created_at FROM devlog_comments",
    "SELECT author_id, created_at FROM profile_comments",
    "SELECT liker_id, created_at FROM likes WHERE liker_type = 'User'",
    "SELECT follower_id, created_at FROM follows WHERE follower_type = 'User'",
    "SELECT user_id, created_at FROM fish_catches",
    "SELECT user_id, created_at FROM shop_orders",
    "SELECT user_id, read_at FROM notifications WHERE read_at IS NOT NULL"
  ].freeze

  def self.backfill!
    connection.exec_update(<<~SQL)
      INSERT INTO visit_days (user_id, "on", created_at)
      SELECT DISTINCT events.user_id,
             (events.at AT TIME ZONE 'UTC' AT TIME ZONE
               CASE WHEN zones.name IS NULL THEN 'UTC' ELSE zones.name END)::date,
             now()
      FROM (#{BACKFILL_SOURCES.map { |sql| "(#{sql})" }.join(' UNION ALL ')}) AS events (user_id, at)
      JOIN users ON users.id = events.user_id
      LEFT JOIN pg_timezone_names zones ON zones.name = users.time_zone
      ON CONFLICT (user_id, "on") DO NOTHING
    SQL
  end
end
