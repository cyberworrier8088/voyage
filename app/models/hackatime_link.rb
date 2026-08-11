# frozen_string_literal: true

# Joins a submission to a named project in Hackatime. Hackatime addresses
# projects by name rather than by id, so the name is the key.
#
# `counted_seconds` is a cache of time logged on or after the owning user's
# start date — never a lifetime total. See RESEARCH.md for how that window is
# applied and what is unverified about it.
class HackatimeLink < ApplicationRecord
  belongs_to :project

  has_one :user, through: :project

  validates :hackatime_project_name, presence: true, length: { maximum: 255 },
            uniqueness: { scope: :project_id, case_sensitive: false,
                          message: "is already linked to this project" }
  validates :counted_seconds, numericality: { greater_than_or_equal_to: 0, only_integer: true }

  scope :stale, ->(older_than: 15.minutes.ago) {
    where(counted_at: nil).or(where(counted_at: ...older_than))
  }

  def counted_hours = (counted_seconds / 3600.0).round(1)

  def never_counted? = counted_at.nil?
end
