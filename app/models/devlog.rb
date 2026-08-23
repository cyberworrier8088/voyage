# frozen_string_literal: true

# A short note about work in progress, attached to a submission.
#
# The one place tracked time touches standing, and it touches it as a *gate*
# and never as a rate: hours decide when the next slot opens, never what the
# slot is worth. Ten hours and seven hours pay the same.
#
# Optional throughout. Nothing about a submission's own review depends on
# whether anybody wrote one, and a submission with no devlogs at all is
# approved and paid exactly as it would have been.
class Devlog < ApplicationRecord
  include Hours
  include AttachedMedia

  belongs_to :project
  belongs_to :user
  belongs_to :reviewer, class_name: "User", optional: true

  BODY_MAX = 2_000
  BODY_MIN = 40
  # A reviewer's note is a sentence or two, and the participant reads it inside
  # a row on their own timeline. The form caps it too, but the form is not the
  # thing that has to hold.
  NOTE_MAX = 500

  # One image or one video, and the ceiling is generous because the thing worth
  # showing is often a screen recording. Anything a browser will not play back
  # on its own is refused on upload rather than stored and then discovered to
  # be unwatchable by the reviewer who opens it.
  MEDIA_TYPES = %w[
    image/png image/jpeg image/gif image/webp image/avif
    video/mp4 video/webm video/quicktime
  ].freeze
  MEDIA_MAX_BYTES = 50.megabytes

  # The second gate, and the one that is about the submission rather than the
  # writer: three hours of tracked work on it before there is anything worth
  # writing up. A constant and not a setting, because it is the floor of what
  # "started" means rather than a dial anybody tunes per round.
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
  # Written when it is posted rather than when it is judged, so the history on
  # the submission's own page says a devlog went in even while it is waiting.
  after_create :record_event

  # --- The rate limit ------------------------------------------------------

  # Read from the cache the refresher fills, never from the network, so a
  # render cannot block on Hackatime.
  # The entry this devlog was written into, which is what a DM about it links
  # to. Found through `details` rather than a column, because the trail is
  # append-only and the entry is written after the devlog it names.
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

  # Everything standing between a submission and its next devlog, in the words
  # the page uses to ask for it. Nil when the slot is open, so one method
  # answers both "may I?" and "why not?" and the form cannot drift from the
  # validation that refuses it.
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

  # Rounded up: an hour and one minute short is two hours away as far as
  # somebody reading it is concerned, and rounding down promises a slot that is
  # not there yet.
  def self.spell(seconds)
    hours = (seconds / 3600.0).ceil
    "#{hours} #{'hour'.pluralize(hours)}"
  end

  # --- The lane ------------------------------------------------------------

  # Approving one is a reviewer saying it stands; it is not the payment. The
  # coins land when the submission as a whole is approved, so a devlog cannot
  # be a way to be paid for a submission that never passes review.
  #
  # The exception is a devlog decided *after* its submission was already paid
  # out, which happens whenever a reviewer works through a leftover: there is
  # no later moment to wait for, so it pays here.
  #
  # Silent unless it paid. A reviewer works through the devlogs on a submission
  # before deciding the submission itself, so a message for each one is a run of
  # notifications about a verdict nobody has reached, sometimes ending in a
  # rejection. The one exception is the leftover above: the coins landed, so
  # there is something to say and no later moment to say it in.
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

  # Nothing was paid, so there is nothing to reverse.
  def reject!(reviewer:, note:)
    return false unless pending?

    update!(status: :rejected, reviewer: reviewer, reviewed_at: Time.current,
            review_note: note.presence)
    Notices.devlog(self, approved: false, note: note)
    true
  end

  # Undoing an answer, for the reviewer who pressed the wrong button. Only the
  # last one answered on this submission, so a reviewer can undo what they just
  # did and not go back through a round rewriting history, and never one
  # that has already been paid.
  def unreview!
    return false unless undoable?

    update!(status: :pending, reviewer: nil, reviewed_at: nil, review_note: nil)
  end

  def undoable? = !pending? && !paid? && latest_answer? && project.decidable?

  # The most recently answered devlog on this submission. Ordered by when it
  # was answered rather than when it was written: a reviewer working down a
  # round can answer them in any order. `reorder` because the association is
  # already sorted oldest first, and an appended order would sort inside that.
  def latest_answer?
    project.devlogs.where.not(status: :pending)
           .reorder(reviewed_at: :desc, id: :desc).first&.id == id
  end

  # The payment, from whichever side arrives last: this one when the submission
  # was already released, Project#grant_release! when it is the submission that
  # finishes. Idempotent on `source`, so both calling is one entry.
  def pay!(actor: nil)
    return nil unless approved?

    LedgerEntry.grant!(user: user, kind: :devlogged, source: self, actor: actor || reviewer)
  end

  def paid? = LedgerEntry.exists?(kind: :devlogged, source: self)

  # The same answer for a whole collection in one query, keyed as a set. A
  # timeline of twenty devlogs was twenty of the `paid?` queries above.
  def self.paid_ids(devlog_ids)
    return {}.to_set if devlog_ids.blank?

    LedgerEntry.where(kind: :devlogged, source_type: name, source_id: devlog_ids)
               .pluck(:source_id).to_set
  end

  # The one devlog a reviewer could still take back on this submission: see
  # #latest_answer?. One query here stands in for one per row on a panel.
  def self.latest_answered_id_for(project)
    project.devlogs.where.not(status: :pending)
           .reorder(reviewed_at: :desc, id: :desc).pick(:id)
  end

  # Attached and saved, rather than attached and about to be: a form that came
  # back with errors is holding a file that has no blob behind it yet.
  def media_viewable? = media.attachment&.persisted? || false

  def media_video? = media_viewable? && media.blob.content_type.start_with?("video/")

  # Shown greyed beside a devlog that has not been paid, never added to the
  # total.
  def pending_coins = LedgerEntry::COIN_VALUES["devlogged"]

  private

  def inherit_user
    self.user ||= project&.user
  end

  # Both stamped at write time, so a devlog written today cannot be cheapened
  # by hours logged tomorrow and a later devlog cannot change what an earlier
  # one covered: the writer's running total, and the stretch of it since their
  # last devlog. Stored rather than worked out at render time, because a page
  # of devlogs would otherwise cost a query each.
  #
  # Counted across everything the writer tracks and not only this submission,
  # because the slot it opened is counted that way too.
  def stamp_seconds
    self.seconds_at = user&.counted_seconds.to_i
    previous = self.class.where(user_id: user_id).maximum(:seconds_at).to_i
    self.covered_seconds = [ seconds_at - previous, 0 ].max
  end

  # The writer is the actor: this entry is the participant's act, and the
  # reviewer's answer to it is the devlog's own status.
  # `details` carries the id so the history can render the devlog itself,
  # markdown, file and verdict included, rather than a flattened copy of what
  # it said when it was written. The opening stays on the row as the fallback
  # for a devlog that has since gone.
  def record_event
    project.events.create!(actor: user, kind: :devlogged, visibility: :shared,
                           body: body.truncate(160), details: { "devlog_id" => id })
  end

  def must_be_the_project_owner
    return if project.blank? || user.blank?

    errors.add(:base, "You can only write a devlog on your own submission.") if project.user_id != user_id
  end

  # On the record and not just the form: a gate that only exists in a
  # controller is a gate with nothing behind it.
  def the_slot_must_be_open
    return if project.blank? || user.blank?
    return if project.user_id != user_id

    reason = self.class.gate(project)
    errors.add(:base, reason) if reason
  end
end
