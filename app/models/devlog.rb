# frozen_string_literal: true

# A short note about work in progress, attached to a submission.
#
# The main repeatable earner, and the one place in the app where tracked time
# touches standing at all. It touches it as a *gate* and never as a rate: hours
# decide when the next slot opens, never how much the slot is worth. Ten hours
# and seven hours pay exactly the same, which is what stops this becoming the
# thing the rest of the app refuses to be: a way to convert seconds into rank.
class Devlog < ApplicationRecord
  belongs_to :project
  belongs_to :user
  belongs_to :reviewer, class_name: "User", optional: true

  BODY_MAX = 2_000
  # Long enough that "did a thing" does not clear it, short enough that it is
  # not a second submission form.
  BODY_MIN = 40

  #   pending   written, waiting for the lane
  #   approved  a reviewer said it was real; this is the only state that pays
  #   rejected  not valid, with a line saying why
  enum :status, { pending: 0, approved: 1, rejected: 2 }, validate: true, default: :pending

  validates :body, presence: true, length: { minimum: BODY_MIN, maximum: BODY_MAX }
  validate :must_be_the_project_owner
  validate :must_have_waited, on: :create

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
  scope :awaiting_review, -> { pending.order(:created_at) }

  before_validation :inherit_user, on: :create
  before_validation :stamp_seconds, on: :create

  # --- The rate limit ------------------------------------------------------

  # Tracked seconds since the last devlog. This is the number the gate is
  # about, and it is read from the cache the refresher fills, never from the
  # network, so a page render cannot block on Hackatime.
  def self.seconds_since_last(user)
    user.counted_seconds - (where(user: user).maximum(:seconds_at) || 0)
  end

  def self.interval_seconds = Setting.current.devlog_interval_seconds

  def self.eligible?(user) = seconds_since_last(user) >= interval_seconds

  # What is still to go, floored at zero. A negative remainder is not a real
  # state to draw and every caller would have to clamp it anyway.
  def self.seconds_remaining(user)
    [ interval_seconds - seconds_since_last(user), 0 ].max
  end

  # --- The lane ------------------------------------------------------------

  # Paid here and nowhere else. Approval is the only state that pays, so there
  # is never a number to take back. The pending amount was only ever shown
  # greyed, and greyed is not the total.
  def approve!(reviewer:, note: nil)
    return false unless pending?

    # A rank or a badge crossed by this devlog rides along in the same DM.
    extra = Notices.standing_change(user) do
      transaction do
        update!(status: :approved, reviewer: reviewer, reviewed_at: Time.current,
                review_note: note.presence)
        project.events.create!(actor: reviewer, kind: :devlogged, visibility: :shared,
                               body: body.truncate(160))
        Award.grant!(user: user, kind: :devlogged, source: self, actor: reviewer)
      end
    end

    Notices.devlog(self, approved: true, note: note, extra: extra)
    true
  end

  # No award, and no clawback either. Nothing was paid, so there is nothing to
  # reverse. The note is the whole substance of a rejection here.
  def reject!(reviewer:, note:)
    return false unless pending?

    update!(status: :rejected, reviewer: reviewer, reviewed_at: Time.current,
            review_note: note.presence)
    Notices.devlog(self, approved: false, note: note)
    true
  end

  # What a participant is shown beside a pending devlog. Greyed, and never
  # added to the displayed total.
  def pending_coins = Award::ACTS["devlogged"].first

  private

  def inherit_user
    self.user ||= project&.user
  end

  # Snapshotted at write time, not read time. The next slot opens an interval
  # past this reading, so a devlog written today cannot be cheapened by hours
  # logged tomorrow.
  def stamp_seconds
    self.seconds_at = user&.counted_seconds.to_i
  end

  def must_be_the_project_owner
    return if project.blank? || user.blank?

    errors.add(:base, "You can only write a devlog on your own submission.") if project.user_id != user_id
  end

  # Checked on the record and not just the form: this is the gate, and a gate
  # that only exists in a controller is a gate with a door beside it.
  def must_have_waited
    return if user.blank?
    return if self.class.eligible?(user)

    hours = (self.class.seconds_remaining(user) / 3600.0).ceil
    errors.add(:base, "The next devlog opens after about #{hours} more #{'hour'.pluralize(hours)} of tracked time.")
  end
end
