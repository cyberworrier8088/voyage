# frozen_string_literal: true

# Hackatime time on a member's Voyage-linked projects for one New York calendar day (Stats::TIME_ZONE).
class CodingDay < ApplicationRecord
  # A member counts as coding on a day once this much time is tracked on linked projects.
  THRESHOLD_SECONDS = 15.minutes.to_i

  belongs_to :user

  scope :coded, -> { where(seconds: THRESHOLD_SECONDS..) }

  def self.record!(user, on:, seconds:)
    upsert({ user_id: user.id, on: on, seconds: seconds.to_i }, unique_by: %i[user_id on])
  end
end
