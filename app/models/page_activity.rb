# frozen_string_literal: true

# Seconds a member had a visible tab open on one route, in 5-minute UTC buckets.
class PageActivity < ApplicationRecord
  BUCKET = 5.minutes
  HEARTBEAT = 60
  KEEP_FOR = 90.days

  belongs_to :user

  def self.bucket_for(time) = Time.at((time.to_i / BUCKET.to_i) * BUCKET.to_i).utc

  def self.record!(user, page:, at: Time.current)
    upsert_all([ { user_id: user.id, bucket_at: bucket_for(at), page: page, seconds: HEARTBEAT } ],
               unique_by: %i[user_id bucket_at page], record_timestamps: false,
               on_duplicate: Arel.sql("seconds = LEAST(page_activities.seconds + #{HEARTBEAT}, #{BUCKET.to_i})"))
  end

  def self.page_for(path)
    route = Rails.application.routes.recognize_path(path.to_s.split("?").first.presence || "/")
    "#{route[:controller]}##{route[:action]}"
  rescue ActionController::RoutingError
    "other"
  end
end
