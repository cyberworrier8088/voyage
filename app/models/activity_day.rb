# frozen_string_literal: true

class ActivityDay < ApplicationRecord
  # Replaced by CodingDay; drop the column once no running code reads it.
  self.ignored_columns += [ "linked_seconds" ]

  belongs_to :user

  # Without prefix: :day, `frozen: 2` would silently override Object#frozen?. `act` rows are legacy: site activity no longer counts.
  enum :source, { tracked: 0, act: 1, frozen: 2 },
       prefix: :day, validate: true, default: :tracked

  validates :on, presence: true, uniqueness: { scope: :user_id }
  validates :seconds, numericality: { greater_than_or_equal_to: 0, only_integer: true }

  # Settles the week the day belongs to, so a late Hackatime fetch for Sunday still pays that week.
  after_save_commit -> { Quests::Weekly.settle!(user, on: on) }, if: -> { seconds.positive? && saved_change_to_seconds? }

  scope :newest_first, -> { order(on: :desc) }

  # Threshold read at call time, not stored, so lowering it later re-qualifies already-recorded days.
  def qualified?(threshold = Setting.current.streak_threshold_seconds)
    day_frozen? || seconds >= threshold
  end

  # Idempotent; row lock makes read-compute-write atomic against a concurrent refresh.
  def self.record!(user:, on:, seconds: 0, source: :tracked)
    transaction do
      day = user.activity_days.where(on: on).lock!.first

      unless day
        begin
          return user.activity_days.create!(on: on, seconds: seconds.to_i,
                                            source: source)
        rescue ActiveRecord::RecordNotUnique
          day = user.activity_days.where(on: on).lock!.first
        end
      end

      day.seconds = [ day.seconds.to_i, seconds.to_i ].max
      day.source = source if replaces?(day, source.to_s)
      day.save!
      day
    end
  end

  # A freeze covers a tracked day under the threshold, and is replaced only once that day reaches the threshold.
  def self.replaces?(day, source)
    worked = day.seconds >= Setting.current.streak_threshold_seconds
    case source
    when "act" then true
    when "frozen" then day.day_tracked? && !worked
    else day.day_frozen? && worked
    end
  end
  private_class_method :replaces?
end
