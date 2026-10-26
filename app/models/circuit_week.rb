# frozen_string_literal: true

# One Monday-to-Sunday (UTC) run for a circuit. `coins_per_member` is copied from the settings when the
# week ends, so a rate change later leaves weeks still waiting on approval as they were.
class CircuitWeek < ApplicationRecord
  belongs_to :circuit
  has_many :members, class_name: "CircuitWeekMember", dependent: :destroy

  enum :status, { open: 0, pending: 1, completed: 2, missed: 3 }, validate: true

  # Uniqueness is left to the unique index: a model validation would raise RecordInvalid
  # before create_or_find_by! in Circuit#current_week! could fall back to the find.
  validates :starts_on, presence: true

  scope :ended, -> { where.not(status: :open) }
  scope :newest_first, -> { order(starts_on: :desc) }
  scope :oldest_first, -> { order(:starts_on) }

  def self.monday_of(time = Time.current) = time.utc.to_date.beginning_of_week(:monday)

  def self.current_starts_on = monday_of

  def self.days_left_now = ((monday_of + 7).in_time_zone("UTC").beginning_of_day - Time.current).fdiv(1.day).ceil

  def starts_at = starts_on.in_time_zone("UTC").beginning_of_day

  # Exclusive: the first second of the next Monday.
  def ends_at = starts_at + 7.days

  def ended_on = starts_on + 6

  def ended? = ends_at <= Time.current

  def current? = starts_on == self.class.current_starts_on

  def days_left = [ (ends_at - Time.current).fdiv(1.day).ceil, 0 ].max

  def counted_members = members.counted.includes(user: { avatar_attachment: :blob }).order(:id)

  # The rate shown while the week is still open is the live setting; it is only pinned at the end.
  def rate = open? ? Setting.current.circuit_coins_per_member : coins_per_member

  def payout_each = rate * members.count(&:counted?)

  def settled? = settled_at.present?

  def label = "Week of #{starts_on.strftime('%-d %b')}"

  def label_in_sentence = "week of #{starts_on.strftime('%-d %b')}"
end
