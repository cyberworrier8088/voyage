# frozen_string_literal: true

# One day a participant did something. The streak is computed from these.
class ActivityDay < ApplicationRecord
  belongs_to :user

  #   tracked  Hackatime says they were working
  #   act      they shipped, reshipped, or wrote a devlog. Shipping
  #            from a phone must not break a streak.
  #   frozen   a freeze was spent to cover a day they missed
  # Prefixed, and load-bearing: unprefixed, `frozen: 2` would define
  # `ActivityDay#frozen?` on top of `Object#frozen?`, and the override would be
  # silent everywhere except the one place something asks whether the object is
  # immutable.
  enum :source, { tracked: 0, act: 1, frozen: 2 },
       prefix: :day, validate: true, default: :tracked

  validates :on, presence: true, uniqueness: { scope: :user_id }
  validates :seconds, numericality: { greater_than_or_equal_to: 0, only_integer: true }

  scope :newest_first, -> { order(on: :desc) }

  # Above the threshold, or qualified by something other than the clock. The
  # threshold is read rather than stored on the row, so lowering it later
  # re-qualifies days that already happened instead of leaving them lost.
  def qualified?(threshold = Setting.current.streak_threshold_seconds)
    !day_tracked? || seconds >= threshold
  end

  # Idempotent, and the reason the refresher can run as often as it likes. An
  # act never downgrades a tracked day and a tracked reading never overwrites a
  # freeze that was already spent to cover it.
  #
  # The lock makes read-compute-write one step: a Hackatime refresh and a grant
  # landing together would otherwise each read the old row and the later save
  # would throw away whichever of them had more. The rescue covers the one gap
  # a row lock cannot — two writers creating the same missing day at once — by
  # re-reading under lock and merging like any other day.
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

  # Which claim on a day wins when two arrive. A freeze is the weakest: it only
  # ever covers a day nothing else did, and a day that turns out to have had
  # real work in it should stop being a spent freeze.
  def self.rank(source) = { "frozen" => 0, "tracked" => 1, "act" => 2 }.fetch(source.to_s)
  private_class_method :rank
end
