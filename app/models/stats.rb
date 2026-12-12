# frozen_string_literal: true

module Stats
  CACHE_TTL = 10.minutes

  # Which date "today" is, and where signup days start. Visit days stay each member's own date.
  TIME_ZONE = "America/New_York"

  RANGES = { "30d" => 30, "90d" => 90, "all" => nil }.freeze

  SEGMENTS = {
    "all" => "Everyone",
    "hackatime" => "Hackatime linked",
    "no_hackatime" => "No Hackatime",
    "circuit" => "In a circuit",
    "no_circuit" => "Not in a circuit",
    "experienced" => "Experienced",
    "beginner" => "Beginner",
    "unsure" => "Unsure of level",
    "skipped_onboarding" => "Skipped onboarding",
    "referred" => "Came from a referral"
  }.freeze

  # Targets the page marks each figure against; ratios are 0..1.
  TARGETS = {
    next_day: 0.30,
    week_two: 0.25,
    month_two: 0.15,
    stickiness: 0.20,
    weekly_churn: 0.30,
    median_review_hours: 72
  }.freeze

  def self.fetch(name, filter, &)
    Rails.cache.fetch([ "admin-stats", name, filter.cache_key ], expires_in: CACHE_TTL, &)
  end

  def self.ratio(part, whole) = whole.to_i.zero? ? nil : part.to_f / whole

  def self.median(values) = percentile(values, 0.5)

  def self.percentile(values, fraction)
    sorted = values.compact.sort
    return nil if sorted.empty?

    sorted[((sorted.size - 1) * fraction).round]
  end
end
