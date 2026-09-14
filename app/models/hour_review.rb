# frozen_string_literal: true

class HourReview < ApplicationRecord
  include Hours

  # The share of AI-coded time that counts is documented here and nowhere else, so a change is one number in one place.
  AI_SHARE = Rational(1, 3)

  belongs_to :project
  belongs_to :reviewer, class_name: "User", optional: true
  has_many :review_returns, dependent: :destroy

  validates :approved_seconds, :tracked_seconds, :previous_tracked_seconds,
            :ai_seconds, :previous_ai_seconds, :computed_seconds,
            numericality: { greater_than_or_equal_to: 0, only_integer: true }
  validates :justification, length: { maximum: 200 }
  # Only when the reviewer moved the number: an approval that takes the computed figure is its own explanation.
  validates :justification, presence: {
    message: "is needed when the hours are changed from the computed figure"
  }, if: :adjusted?

  # Nobody approves hours that were never tracked, enforced here so a console cannot get around it.
  validate :approved_within_the_window

  scope :newest_first, -> { order(created_at: :desc) }
  scope :live, -> { where(reverted_at: nil) }
  scope :reverted, -> { where.not(reverted_at: nil) }

  # Never negative: Hackatime can report less than it did before when a project is renamed away.
  def window_seconds = [ tracked_seconds - previous_tracked_seconds, 0 ].max

  def window_ai_seconds = [ [ ai_seconds - previous_ai_seconds, 0 ].max, window_seconds ].min

  def typed_seconds = window_seconds - window_ai_seconds

  def self.compute(window_seconds:, window_ai_seconds:, ai_reduced: true)
    kept_ai = ai_reduced ? (window_ai_seconds * AI_SHARE).round : window_ai_seconds
    (window_seconds - window_ai_seconds) + kept_ai
  end

  def recompute
    self.computed_seconds = self.class.compute(
      window_seconds: window_seconds, window_ai_seconds: window_ai_seconds,
      ai_reduced: ai_reduced
    )
  end

  def ai_deduction_seconds = ai_reduced ? window_ai_seconds - (window_ai_seconds * AI_SHARE).round : 0

  def manual_adjustment_seconds = approved_seconds - computed_seconds

  def adjusted? = approved_seconds != computed_seconds

  def exported? = exported_at.present?

  def reverted? = reverted_at.present?

  def unified_submitted? = unified_submitted_at.present?

  # At most one, held by the partial unique index.
  def open_return = review_returns.open.first

  def approved_hours = hours(approved_seconds)
  def window_hours = hours(window_seconds)
  def window_ai_hours = hours(window_ai_seconds)
  def tracked_hours = hours(tracked_seconds)
  def computed_hours = hours(computed_seconds)
  def ai_deduction_hours = hours(ai_deduction_seconds)

  def ai_share = window_seconds.zero? ? 0.0 : (window_ai_seconds.to_f / window_seconds)

  private

  def approved_within_the_window
    return if approved_seconds.to_i <= window_seconds

    errors.add(:approved_seconds, "is more than the #{window_hours}h tracked since the last review")
  end
end
