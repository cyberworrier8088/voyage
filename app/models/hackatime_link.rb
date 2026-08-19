# frozen_string_literal: true

# Joins a submission to a named project in Hackatime. Hackatime addresses
# projects by name rather than by id, so the name is the key.
#
# `counted_seconds` is a cache of time logged on or after the owning user's
# start date, never a lifetime total. See RESEARCH.md for how that window is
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

  # Hackatime has named the category `ai_coding` and, on older builds, `ai`.
  # Both are read, and only one of them is ever present, so summing is safe.
  AI_CATEGORIES = %w[ai_coding ai].freeze

  def self.ai_seconds_from(categories)
    categories.to_h.values_at(*AI_CATEGORIES).compact.sum
  end

  def counted_hours = (counted_seconds / 3600.0).round(1)

  # Null means Hackatime never said, which is not the same as no AI time.
  def ai_split_known? = ai_seconds.present?

  def ai_hours = (ai_seconds.to_i / 3600.0).round(1)

  def ai_share = counted_seconds.zero? ? 0.0 : (ai_seconds.to_i.to_f / counted_seconds)

  def never_counted? = counted_at.nil?
end
