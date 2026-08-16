# frozen_string_literal: true

# A short note about work in progress, attached to a submission.
#
# The one place tracked time touches standing, and it touches it as a *gate*
# and never as a rate: hours decide when the next slot opens, never what the
# slot is worth. Ten hours and seven hours pay the same.
class Devlog < ApplicationRecord
  belongs_to :project
  belongs_to :user
  belongs_to :reviewer, class_name: "User", optional: true

  BODY_MAX = 2_000
  BODY_MIN = 40

  # `approved` is the only state that pays.
  enum :status, { pending: 0, approved: 1, rejected: 2 }, validate: true, default: :pending

  validates :body, presence: true, length: { minimum: BODY_MIN, maximum: BODY_MAX }
  validate :must_be_the_project_owner
  validate :must_have_waited, on: :create

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
  scope :awaiting_review, -> { pending.order(:created_at) }

  before_validation :inherit_user, on: :create
  before_validation :stamp_seconds, on: :create

  # --- The rate limit ------------------------------------------------------

  # Read from the cache the refresher fills, never from the network, so a
  # render cannot block on Hackatime.
  def self.seconds_since_last(user)
    user.counted_seconds - (where(user: user).maximum(:seconds_at) || 0)
  end

  def self.interval_seconds = Setting.current.devlog_interval_seconds

  def self.eligible?(user) = seconds_since_last(user) >= interval_seconds

  def self.seconds_remaining(user)
    [ interval_seconds - seconds_since_last(user), 0 ].max
  end

  # --- The lane ------------------------------------------------------------

  # Approval is the only state that pays, so there is never a number to take
  # back: a pending amount is only ever shown greyed.
  def approve!(reviewer:, note: nil)
    return false unless pending?

    extra = Notices.standing_change(user) do
      transaction do
        update!(status: :approved, reviewer: reviewer, reviewed_at: Time.current,
                review_note: note.presence)
        project.events.create!(actor: reviewer, kind: :devlogged, visibility: :shared,
                               body: body.truncate(160))
        LedgerEntry.grant!(user: user, kind: :devlogged, source: self, actor: reviewer)
      end
    end

    Notices.devlog(self, approved: true, note: note, extra: extra)
    true
  end

  # Nothing was paid, so there is nothing to reverse.
  def reject!(reviewer:, note:)
    return false unless pending?

    update!(status: :rejected, reviewer: reviewer, reviewed_at: Time.current,
            review_note: note.presence)
    Notices.devlog(self, approved: false, note: note)
    true
  end

  # Shown greyed beside a pending devlog, never added to the total.
  def pending_coins = LedgerEntry::COIN_VALUES["devlogged"]

  private

  def inherit_user
    self.user ||= project&.user
  end

  # At write time, so a devlog written today cannot be cheapened by hours
  # logged tomorrow.
  def stamp_seconds
    self.seconds_at = user&.counted_seconds.to_i
  end

  def must_be_the_project_owner
    return if project.blank? || user.blank?

    errors.add(:base, "You can only write a devlog on your own submission.") if project.user_id != user_id
  end

  # On the record and not just the form: a gate that only exists in a
  # controller is a gate with a door beside it.
  def must_have_waited
    return if user.blank?
    return if self.class.eligible?(user)

    hours = (self.class.seconds_remaining(user) / 3600.0).ceil
    errors.add(:base, "The next devlog opens after about #{hours} more #{'hour'.pluralize(hours)} of tracked time.")
  end
end
