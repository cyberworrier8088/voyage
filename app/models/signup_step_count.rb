# frozen_string_literal: true

# How many signed-out browsers reached each step before signup, per New York day and utm_source.
# Only totals are kept: nothing here identifies a visitor.
class SignupStepCount < ApplicationRecord
  KEYS = %w[
    landing_viewed email_entered story_skipped username_claimed experience_answered quest_accepted sign_in_shown
  ].freeze

  def self.increment!(key, utm_source:)
    raise ArgumentError, "unknown signup step #{key}" unless KEYS.include?(key)

    upsert_all([ { on: Time.current.in_time_zone(Stats::TIME_ZONE).to_date, key: key, utm_source: utm_source.to_s, visitors: 1 } ],
               unique_by: %i[on key utm_source], record_timestamps: false,
               on_duplicate: Arel.sql("visitors = signup_step_counts.visitors + 1"))
  end
end
