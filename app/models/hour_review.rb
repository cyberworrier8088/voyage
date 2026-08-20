# frozen_string_literal: true

# How many hours one round of review approved a submission for.
#
# One row per approval round, not one per project. A reship is reviewed again,
# and the second round only ever covers the hours tracked since the first, so
# a running total on the project would lose the shape of what was decided when.
#
# The rule the platform applies before anyone types anything: time Hackatime
# attributes to AI coding counts for a third of itself. A reviewer can switch
# that off for a round, and can type any number they like over the top of it,
# but a number that differs from the computed one has to be justified in one
# line and the line is kept.
class HourReview < ApplicationRecord
  # The share of AI-coded time that counts. Documented here and nowhere else,
  # so a change is one number in one place.
  AI_SHARE = Rational(1, 3)

  belongs_to :project
  belongs_to :reviewer, class_name: "User", optional: true

  validates :approved_seconds, :tracked_seconds, :previous_tracked_seconds,
            :ai_seconds, :previous_ai_seconds, :computed_seconds,
            numericality: { greater_than_or_equal_to: 0, only_integer: true }
  validates :justification, length: { maximum: 200 }
  # Only when the reviewer moved the number: an approval that takes what the
  # platform worked out is its own explanation.
  validates :justification, presence: {
    message: "is needed when the hours are changed from the computed figure"
  }, if: :adjusted?

  # Nobody approves hours that were never tracked. The form says so first and
  # attaches it to the field; this is the same rule where a console cannot get
  # around it.
  validate :approved_within_the_window

  scope :newest_first, -> { order(created_at: :desc) }

  # --- The maths ---------------------------------------------------------

  # Seconds tracked since the previous round. Never negative: Hackatime can
  # report less than it did before when a project is renamed away.
  def window_seconds = [ tracked_seconds - previous_tracked_seconds, 0 ].max

  # AI-coded seconds inside that window, capped by it for the same reason.
  def window_ai_seconds = [ [ ai_seconds - previous_ai_seconds, 0 ].max, window_seconds ].min

  def typed_seconds = window_seconds - window_ai_seconds

  # What the platform proposes: everything typed, plus a third of what the AI
  # wrote when the reduction is on.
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

  # Seconds the AI rule took off this round. Zero when the reduction is off.
  def ai_deduction_seconds = ai_reduced ? window_ai_seconds - (window_ai_seconds * AI_SHARE).round : 0

  # Seconds the reviewer took off (or added) on top of the rule.
  def manual_adjustment_seconds = approved_seconds - computed_seconds

  def adjusted? = approved_seconds != computed_seconds

  def exported? = exported_at.present?

  # --- Reading it --------------------------------------------------------

  def approved_hours = hours(approved_seconds)
  def window_hours = hours(window_seconds)
  def window_ai_hours = hours(window_ai_seconds)
  def tracked_hours = hours(tracked_seconds)
  def computed_hours = hours(computed_seconds)
  def ai_deduction_hours = hours(ai_deduction_seconds)

  # What share of the reviewed window Hackatime says an AI wrote.
  def ai_share = window_seconds.zero? ? 0.0 : (window_ai_seconds.to_f / window_seconds)

  private

  def approved_within_the_window
    return if approved_seconds.to_i <= window_seconds

    errors.add(:approved_seconds, "is more than the #{window_hours}h tracked since the last review")
  end

  def hours(seconds) = (seconds / 3600.0).round(1)
end
