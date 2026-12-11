# frozen_string_literal: true

class ActivityDay < ApplicationRecord
  # A member counts as coding on a day once this much time is tracked on projects linked to Voyage.
  CODING_DAY_SECONDS = 15.minutes.to_i

  belongs_to :user

  scope :coding, -> { where(linked_seconds: CODING_DAY_SECONDS..) }

  # Without prefix: :day, `frozen: 2` would silently override Object#frozen?.
  enum :source, { tracked: 0, act: 1, frozen: 2 },
       prefix: :day, validate: true, default: :tracked

  validates :on, presence: true, uniqueness: { scope: :user_id }
  validates :seconds, numericality: { greater_than_or_equal_to: 0, only_integer: true }

  # Settles the week the day belongs to, so a late Hackatime fetch for Sunday still pays that week.
  after_save_commit -> { Quests::Weekly.settle!(user, on: on) }, if: -> { seconds.positive? && saved_change_to_seconds? }

  scope :newest_first, -> { order(on: :desc) }

  # Threshold read at call time, not stored, so lowering it later re-qualifies already-recorded days.
  def qualified?(threshold = Setting.current.streak_threshold_seconds)
    !day_tracked? || seconds >= threshold
  end

  # Idempotent: source only ever upgrades (frozen < tracked < act); row lock makes read-compute-write atomic against a concurrent refresh.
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
      day.source = source if rank(source) > rank(day.source)
      day.save!
      day
    end
  end

  # Freeze is weakest: real work discovered later should replace a spent freeze.
  def self.rank(source) = { "frozen" => 0, "tracked" => 1, "act" => 2 }.fetch(source.to_s)
  private_class_method :rank
end
