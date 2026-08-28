# frozen_string_literal: true

# One day a participant did something. The streak is computed from these.
class ActivityDay < ApplicationRecord
  belongs_to :user

  #   tracked  Hackatime says they were working
  #   act      they shipped, reshipped, or wrote a devlog (covers shipping from a phone)
  #   frozen   a freeze was spent to cover a missed day
  #
  # prefix: :day is load-bearing — without it, `frozen: 2` would silently
  # override Object#frozen?.
  enum :source, { tracked: 0, act: 1, frozen: 2 },
       prefix: :day, validate: true, default: :tracked

  validates :on, presence: true, uniqueness: { scope: :user_id }
  validates :seconds, numericality: { greater_than_or_equal_to: 0, only_integer: true }

  scope :newest_first, -> { order(on: :desc) }

  # Threshold read at call time, not stored, so lowering it later re-qualifies
  # already-recorded days.
  def qualified?(threshold = Setting.current.streak_threshold_seconds)
    !day_tracked? || seconds >= threshold
  end

  # Idempotent: source only ever upgrades (frozen < tracked < act), seconds
  # only ever increases. Row lock makes read-compute-write atomic against a
  # concurrent Hackatime refresh + grant; the rescue handles two writers
  # racing to create the same missing day.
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
