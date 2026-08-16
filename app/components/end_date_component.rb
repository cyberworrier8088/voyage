# frozen_string_literal: true

# How much of the round is left, when anybody has said.
#
# Absent entirely when `Setting#program_ends_on` is nil, which is the state the
# app is actually in today and therefore the state this was written for first.
# Nothing here invents a date, a deadline or a consequence: the app does not
# know what happens when the round closes, so this says when and stops.
#
# It reads as weather rather than as a countdown. A ticking clock on a map is a
# threat, and the thing being asked of somebody here is to finish a project,
# which nobody does faster for being frightened. So: a season, a number of
# days, and a tone that only sharpens at the very end.
class EndDateComponent < Ui::BaseComponent
  # Under this many days the readout goes warm. Two weeks, because that is
  # about when "later" stops being true.
  NEAR_DAYS = 14

  # And under this it is genuinely urgent and allowed to say so.
  CLOSE_DAYS = 3

  def initialize(ends_on:, today:, **options)
    @ends_on = ends_on&.to_date
    @today = today.to_date
    @options = options
  end

  # The whole component vanishes when nothing is set, and also once the date
  # has passed: "0 days left" on a round that closed last month is worse than
  # silence, and what happens after a round closes has not been decided.
  def render? = @ends_on.present? && days_left.positive?

  private

  def days_left = @days_left ||= (@ends_on - @today).to_i

  def close? = days_left <= CLOSE_DAYS

  def near? = days_left <= NEAR_DAYS

  def tone_class
    return "end-date--close" if close?
    return "end-date--near" if near?

    "end date--far"
  end

  # Weeks while there are enough of them to be worth rounding to, days after
  # that. "Seven weeks" is how somebody thinks about a deadline that far out,
  # and "48 days" is a number they have to convert.
  def readout
    return pluralize(days_left, "day") if days_left < NEAR_DAYS

    pluralize((days_left / 7.0).round, "week")
  end

  def wrapper_attrs = merge_attrs([ "end date", tone_class ], @options)
end
