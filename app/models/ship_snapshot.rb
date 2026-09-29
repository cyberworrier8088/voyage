# frozen_string_literal: true

# The Hackatime time for one ship, fetched for the exact window between the ship before it and
# this one, so a review never depends on what the links or the start date say later.
class ShipSnapshot < ApplicationRecord
  include Hours

  belongs_to :project
  has_many :hour_reviews, dependent: :nullify
  has_one :check_run, class_name: "ProjectCheckRun", dependent: :nullify

  validates :tracked_seconds, numericality: { greater_than_or_equal_to: 0, only_integer: true }
  validates :ai_seconds, numericality: { greater_than_or_equal_to: 0, only_integer: true },
            allow_nil: true

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }

  def self.open!(project, at:)
    project.ship_snapshots.create!(
      window_start_at: project.next_window_start_at, window_end_at: at,
      counting_start_on: project.user.counting_start_on,
      links: project.hackatime_links.map { |link| { "name" => link.hackatime_project_name } }
    )
  end

  def fetched? = fetched_at.present?

  def failed? = fetch_error.present?

  def link_names = links.map { |link| link["name"] }

  def window_ai_seconds = [ ai_seconds.to_i, tracked_seconds ].min

  def tracked_hours = hours(tracked_seconds)

  def ai_hours = hours(window_ai_seconds)

  def ai_share = tracked_seconds.zero? ? 0.0 : (window_ai_seconds.to_f / tracked_seconds)

  def fetch! = Hackatime::SnapshotFetch.call(self)

  def relink!(names)
    return if names.sort == link_names.sort

    update!(links: names.map { |name| { "name" => name } }, tracked_seconds: 0, ai_seconds: nil,
            fetched_at: nil, fetch_error: nil)
    ShipSnapshotFetchJob.perform_later(id)
  end

  def record_fetch!(rows)
    update!(links: rows,
            tracked_seconds: rows.sum { |row| row["seconds"].to_i },
            ai_seconds: rows.sum { |row| row["ai_seconds"].to_i },
            fetched_at: Time.current, fetch_error: nil)
  end
end
