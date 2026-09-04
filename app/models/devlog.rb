# frozen_string_literal: true

# A short note about work in progress, attached to a submission.
#
# Tracked hours gate when the next devlog opens; they don't affect payout
# amount. Devlogs are entirely optional — a submission with none is reviewed
# and paid the same as one with several.
class Devlog < ApplicationRecord
  include Hours
  include AttachedMedia

  belongs_to :project
  belongs_to :user
  belongs_to :reviewer, class_name: "User", optional: true

  BODY_MAX = 2_000
  BODY_MIN = 40
  NOTE_MAX = 500

  # Upload type is validated here, not just client-side, so an unplayable
  # file isn't discovered only when a reviewer opens it.
  MEDIA_TYPES = %w[
    image/png image/jpeg image/gif image/webp image/avif
    video/mp4 video/webm video/quicktime
  ].freeze
  MEDIA_MAX_BYTES = 50.megabytes

  # Minimum tracked time on the submission before its first devlog is
  # allowed. A constant, not a per-round setting.
  PROJECT_MINIMUM_SECONDS = 3.hours.to_i

  # `approved` is the only state that pays.
  enum :status, { pending: 0, approved: 1, rejected: 2 }, validate: true, default: :pending

  has_one_attached :media

  validates :body, presence: true, length: { minimum: BODY_MIN, maximum: BODY_MAX }
  # Anchored at both ends: see HttpUrl for why the \z is load-bearing.
  validates :link, allow_blank: true, length: { maximum: 2_000 },
            format: { with: HttpUrl::FORMAT, message: HttpUrl::MESSAGE }
  validates :review_note, allow_blank: true, length: { maximum: NOTE_MAX }
  validates_attached_media :media, types: MEDIA_TYPES, max_bytes: MEDIA_MAX_BYTES,
                           type_message: "must be an image (PNG, JPEG, GIF, WebP, AVIF) " \
                                         "or a video (MP4, WebM, MOV)",
                           size_message: "must be smaller than %{mb}MB"
  validate :must_be_the_project_owner
  validate :the_slot_must_be_open, on: :create

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
  scope :oldest_first, -> { order(:created_at, :id) }
  scope :awaiting_review, -> { pending.order(:created_at) }

  before_validation :inherit_user, on: :create
  before_validation :stamp_seconds, on: :create
  # Recorded on post, not on review, so the timeline shows a pending devlog.
  after_create :record_event
  # Posting counts, not approval: immediate feedback, and spam is already
  # gated by the tracked-hours requirement between devlogs.
  after_create_commit -> { Campaigns::Progress.record!(user: user, kind: :write_devlogs, subject: self) }

  # --- The rate limit ------------------------------------------------------

  # The project_event this devlog was recorded into. Looked up via `details`
  # (not a column) since the event log is append-only and written after.
  def event
    @event ||= project.events.shared.where(kind: :devlogged)
                      .find { |entry| entry.details&.dig("devlog_id") == id }
  end

  def covered_hours = hours(covered_seconds)

  def self.seconds_since_last(user)
    user.counted_seconds - (where(user: user).maximum(:seconds_at) || 0)
  end

  def self.interval_seconds = Setting.current.devlog_interval_seconds

  def self.seconds_remaining(user)
    [ interval_seconds - seconds_since_last(user), 0 ].max
  end

  # Reason the next devlog is blocked, or nil if the slot is open. Shared by
  # the form (why not?) and the validation (may I?) so they can't drift.
  def self.gate(project)
    return "This submission is closed, so there is nothing left to devlog." unless project.devloggable?

    short = PROJECT_MINIMUM_SECONDS - project.counted_seconds
    if short.positive?
      return "The first devlog opens once this submission has #{spell(PROJECT_MINIMUM_SECONDS)} " \
             "of tracked time on it, which is #{spell(short)} away."
    end

    wait = seconds_remaining(project.user)
    return "The next devlog opens after another #{spell(wait)} of tracked time." if wait.positive?

    nil
  end

  def self.open_for?(project) = gate(project).nil?

  # Rounded up so we never promise a slot that isn't open yet.
  def self.spell(seconds)
    hours = (seconds / 3600.0).ceil
    "#{hours} #{'hour'.pluralize(hours)}"
  end

  # --- The lane ------------------------------------------------------------

  # Approving a devlog isn't payment by itself — coins land when the whole
  # submission is approved, except when the submission was already paid out
  # (a leftover devlog reviewed after the fact), where this pays directly.
  # Notification only fires in that leftover case, to avoid spamming a
  # per-devlog verdict before the submission itself has been decided.
  def approve!(reviewer:, note: nil)
    return false unless pending?

    entry = nil
    extra = Notices.standing_change(user) do
      transaction do
        update!(status: :approved, reviewer: reviewer, reviewed_at: Time.current,
                review_note: note.presence)
        entry = pay!(actor: reviewer) if project.reward_released?
      end
    end

    Notices.devlog(self, approved: true, note: note, paid: true, extra: extra) if entry.present?
    true
  end

  def reject!(reviewer:, note:)
    return false unless pending?

    update!(status: :rejected, reviewer: reviewer, reviewed_at: Time.current,
            review_note: note.presence)
    Notices.devlog(self, approved: false, note: note)
    true
  end

  # Only undoes the most recently answered devlog on the submission, and
  # never one already paid — see #undoable?.
  def unreview!
    return false unless undoable?

    update!(status: :pending, reviewer: nil, reviewed_at: nil, review_note: nil)
  end

  def undoable? = !pending? && !paid? && latest_answer? && project.decidable?

  # Ordered by reviewed_at, not created_at, since reviewers can answer
  # devlogs out of order. `reorder` overrides the association's default sort.
  def latest_answer?
    project.devlogs.where.not(status: :pending)
           .reorder(reviewed_at: :desc, id: :desc).first&.id == id
  end

  # Called from here or from Project#grant_release!, whichever finishes last.
  # Idempotent on `source`, so both calling it produces one ledger entry.
  def pay!(actor: nil)
    return nil unless approved?

    LedgerEntry.grant!(user: user, kind: :devlogged, source: self, actor: actor || reviewer)
  end

  # Net of reversals: a payout clawed back by an approval revert leaves the
  # devlog unpaid, so a later re-release can pay it again.
  def paid? = LedgerEntry.paid?(user: user, kind: :devlogged, source: self)

  # Batched version of #paid? to avoid N+1 queries on a timeline.
  def self.paid_ids(devlog_ids)
    return {}.to_set if devlog_ids.blank?

    paid = LedgerEntry.where(kind: :devlogged, source_type: name, source_id: devlog_ids)
                      .group(:source_id).count
    reversed = LedgerEntry.where(kind: :devlog_reversed, source_type: name, source_id: devlog_ids)
                          .group(:source_id).count
    paid.filter_map { |id, count| id if count > reversed.fetch(id, 0) }.to_set
  end

  # Batched version of #latest_answer? for a review panel listing.
  def self.latest_answered_id_for(project)
    project.devlogs.where.not(status: :pending)
           .reorder(reviewed_at: :desc, id: :desc).pick(:id)
  end

  # Requires a persisted attachment, not just a present one: a form re-rendered
  # after a validation error holds a file with no blob behind it yet.
  def media_viewable? = media.attachment&.persisted? || false

  def media_video? = media_viewable? && media.blob.content_type.start_with?("video/")

  def pending_coins = LedgerEntry::COIN_VALUES["devlogged"]

  private

  def inherit_user
    self.user ||= project&.user
  end

  # Stamped at write time (not computed at render) so later hours can't
  # retroactively change what an earlier devlog covered. Counted across all
  # of the writer's tracked time, not just this submission.
  def stamp_seconds
    self.seconds_at = user&.counted_seconds.to_i
    previous = self.class.where(user_id: user_id).maximum(:seconds_at).to_i
    self.covered_seconds = [ seconds_at - previous, 0 ].max
  end

  # `details` carries the devlog id so history can render the live devlog
  # (markdown, file, verdict) rather than a stale copy; `body` is kept too as
  # a fallback if the devlog is later deleted.
  def record_event
    project.events.create!(actor: user, kind: :devlogged, visibility: :shared,
                           body: body.truncate(160), details: { "devlog_id" => id })
  end

  def must_be_the_project_owner
    return if project.blank? || user.blank?

    errors.add(:base, "You can only write a devlog on your own submission.") if project.user_id != user_id
  end

  # Enforced at the model level, not just the controller, so the gate holds
  # regardless of entry point.
  def the_slot_must_be_open
    return if project.blank? || user.blank?
    return if project.user_id != user_id

    reason = self.class.gate(project)
    errors.add(:base, reason) if reason
  end
end
