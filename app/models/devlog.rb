# frozen_string_literal: true

class Devlog < ApplicationRecord
  include Hours
  include AttachedMedia
  include Mentioning

  acts_as_likeable

  belongs_to :project
  belongs_to :user
  belongs_to :reviewer, class_name: "User", optional: true
  has_many :devlog_comments, dependent: :destroy
  has_many :likes, as: :likeable, dependent: :destroy

  BODY_MAX = 2_000
  BODY_MIN = 40
  NOTE_MAX = 500

  MEDIA_TYPES = %w[
    image/png image/jpeg image/gif image/webp image/avif
    video/mp4 video/webm video/quicktime
  ].freeze
  MEDIA_MAX_BYTES = 50.megabytes

  PROJECT_MINIMUM_SECONDS = 3.hours.to_i

  enum :status, { pending: 0, approved: 1, rejected: 2 }, validate: true, default: :pending

  has_one_attached :media do |attachable|
    attachable.variant :display, resize_to_limit: [ 1200, 1200 ], format: :webp, preprocessed: :media_resizable?
  end

  validates :body, presence: { message: "is empty. Try writing a bit about what you completed!" },
            length: { minimum: BODY_MIN, maximum: BODY_MAX,
                      too_short: "needs at least %{count} characters" }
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
  scope :publicly_listed, -> {
    joins(project: :user).where(projects: { deleted_at: nil }).merge(User.publicly_visible)
                         .where.not(status: :rejected)
  }

  before_validation :inherit_user, on: :create
  before_validation :stamp_seconds, on: :create
  after_create :record_event
  after_create_commit -> { Campaigns::Progress.record!(user: user, kind: :write_devlogs, subject: self) }

  def event
    @event ||= project.events.shared.where(kind: :devlogged)
                      .find { |entry| entry.details&.dig("devlog_id") == id }
  end

  def covered_hours = hours(covered_seconds)

  def mention_author = user

  def mention_path
    Notification.routes.project_path(project, anchor: "devlog_#{id}")
  end

  def self.seconds_since_last(user)
    user.counted_seconds - (where(user: user).maximum(:seconds_at) || 0)
  end

  def self.interval_seconds = Setting.current.devlog_interval_seconds

  def self.seconds_remaining(user)
    [ interval_seconds - seconds_since_last(user), 0 ].max
  end

  def self.gate(project)
    return "You cannot devlog to this project currently." unless project.devloggable?

    short = PROJECT_MINIMUM_SECONDS - project.counted_seconds
    if short.positive?
      return "You can start devlogging once you have #{spell(PROJECT_MINIMUM_SECONDS)} tracked " \
             "(#{spell(short)} to go)."
    end

    wait = seconds_remaining(project.user)
    return "The next devlog can be made after #{spell(wait)} of tracked time." if wait.positive?

    nil
  end

  def self.open_for?(project) = gate(project).nil?

  def self.spell(seconds)
    hours = (seconds / 3600.0).ceil
    "#{hours} #{'hour'.pluralize(hours)}"
  end

  # Coins land with the whole submission, except when it was already paid out; then this pays directly and notifies once.
  def approve!(reviewer:, note: nil)
    return false unless answerable?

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
    return false unless answerable?

    update!(status: :rejected, reviewer: reviewer, reviewed_at: Time.current,
            review_note: note.presence)
    Notices.devlog(self, approved: false, note: note)
    true
  end

  # Devlogs are reviewed as part of a submission, so they stay pending until the project is shipped or reshipped.
  def answerable? = pending? && project.decidable?

  # Only undoes the most recently answered devlog, and never one already paid — see #undoable?.
  def unreview!
    return false unless undoable?

    update!(status: :pending, reviewer: nil, reviewed_at: nil, review_note: nil)
  end

  def undoable? = !pending? && !paid? && latest_answer? && project.decidable?

  def latest_answer?
    project.devlogs.where.not(status: :pending)
           .reorder(reviewed_at: :desc, id: :desc).first&.id == id
  end

  # Called from here or Project#grant_release!, whichever finishes last; idempotent on `source` so it pays once.
  def pay!(actor: nil)
    return nil unless approved?

    LedgerEntry.grant!(user: user, kind: :devlogged, source: self, actor: actor || reviewer)
  end

  # Net of reversals: a payout clawed back by an approval revert leaves the devlog unpaid, so a later re-release can pay it again.
  def paid? = LedgerEntry.paid?(user: user, kind: :devlogged, source: self)

  def self.paid_ids(devlog_ids)
    return {}.to_set if devlog_ids.blank?

    paid = LedgerEntry.where(kind: :devlogged, source_type: name, source_id: devlog_ids)
                      .group(:source_id).count
    reversed = LedgerEntry.where(kind: :devlog_reversed, source_type: name, source_id: devlog_ids)
                          .group(:source_id).count
    paid.filter_map { |id, count| id if count > reversed.fetch(id, 0) }.to_set
  end

  def self.latest_answered_id_for(project)
    project.devlogs.where.not(status: :pending)
           .reorder(reviewed_at: :desc, id: :desc).pick(:id)
  end

  def media_viewable? = media.attachment&.persisted? || false

  def media_video? = media_viewable? && media.blob.content_type.start_with?("video/")

  def media_resizable? = resizable_attachment?(:media)

  def media_for_display = attachment_for_display(:media, :display)

  def pending_coins = LedgerEntry::COIN_VALUES["devlogged"]

  private

  def inherit_user
    self.user ||= project&.user
  end

  # Stamped at write time so later hours can't retroactively change what an earlier devlog covered.
  def stamp_seconds
    self.seconds_at = user&.counted_seconds.to_i
    previous = self.class.where(user_id: user_id).maximum(:seconds_at).to_i
    self.covered_seconds = [ seconds_at - previous, 0 ].max
  end

  # `body` is kept on the event as a fallback for history if the devlog is later deleted.
  def record_event
    project.events.create!(actor: user, kind: :devlogged, visibility: :shared,
                           body: body.truncate(160), details: { "devlog_id" => id })
  end

  def must_be_the_project_owner
    return if project.blank? || user.blank?

    errors.add(:base, "You can only devlog on your own project.") if project.user_id != user_id
  end

  def the_slot_must_be_open
    return if project.blank? || user.blank?
    return if project.user_id != user_id

    reason = self.class.gate(project)
    errors.add(:base, reason) if reason
  end
end
