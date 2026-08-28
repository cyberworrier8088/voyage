# frozen_string_literal: true

# How much of the round is left, when Setting#program_ends_on is set.
class EndDateComponent < Ui::BaseComponent
  # Under this many days the readout goes warm.
  NEAR_DAYS = 14

  # Under this it's flagged as urgent.
  CLOSE_DAYS = 3

  def initialize(ends_on:, today:)
    @ends_on = ends_on&.to_date
    @today = today.to_date
  end

  # Also hidden once the date has passed — no "0 days left" on a closed round.
  def render? = @ends_on.present? && days_left.positive?

  private

  def days_left = @days_left ||= (@ends_on - @today).to_i

  def close? = days_left <= CLOSE_DAYS

  def near? = days_left <= NEAR_DAYS

  def tone_class
    return "end-date--close" if close?
    return "end-date--near" if near?

    "end-date--far"
  end

  # Weeks when there's enough of them to round to; days once it's close.
  def readout
    return pluralize(days_left, "day") if days_left < NEAR_DAYS

    pluralize((days_left / 7.0).round, "week")
  end

  def wrapper_class = class_names("end-date mt-4", tone_class)
end
