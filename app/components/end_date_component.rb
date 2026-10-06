# frozen_string_literal: true

class EndDateComponent < Ui::BaseComponent
  NEAR_DAYS = 14

  CLOSE_DAYS = 3

  def initialize(ends_on:, today:)
    @ends_on = ends_on&.to_date
    @today = today.to_date
  end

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

  def readout
    return pluralize(days_left, "day") if days_left < NEAR_DAYS

    pluralize((days_left / 7.0).round, "week")
  end

  def wrapper_class = class_names("end-date home-row", tone_class)
end
