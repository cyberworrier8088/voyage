# frozen_string_literal: true

# A submission. Belongs to exactly one user, carries exactly one screenshot,
# and links to any number of Hackatime projects as evidence of effort.
class Project < ApplicationRecord
  SCREENSHOT_TYPES = %w[image/png image/jpeg image/gif image/webp image/avif].freeze
  SCREENSHOT_MAX_BYTES = 10.megabytes

  belongs_to :user
  has_many :hackatime_links, dependent: :destroy
  has_many :events, -> { oldest_first }, class_name: "ProjectEvent", dependent: :destroy,
           inverse_of: :project
  has_one_attached :screenshot

  accepts_nested_attributes_for :hackatime_links, allow_destroy: true

  # Where the submission stands.
  #
  #   draft      being worked on; only its owner knows it exists
  #   submitted  handed in and waiting for a reviewer
  #   rejected   sent back with a reason; the owner fixes it and ships again
  #   approved   done, and the end of the line
  #
  # A rejection is not a terminal state and does not delete anything: it is the
  # project back in the owner's hands with the reason attached, which is why the
  # same `ship!` serves both the first hand-in and every one after it.
  enum :status, { draft: 0, submitted: 1, rejected: 2, approved: 3 }, validate: true

  # The queue: everything waiting, longest wait first. `shipped_at` and not
  # `created_at`, so a reship goes to the back of the line rather than to the
  # position it held before it was sent back.
  scope :awaiting_review, -> { submitted.order(:shipped_at) }
  scope :reviewed, -> { where(status: [ :approved, :rejected ]) }

  # Fields whose changes are worth an entry in the paper trail. A whitelist,
  # not a blacklist: `status` and `shipped_at` move through the methods below,
  # which write their own far more meaningful entries, and a blacklist would
  # start trailing every column added later by accident.
  TRAILED_FIELDS = %w[title description repo_url demo_url].freeze

  validates :title, presence: true, length: { maximum: 120 }
  validates :description, presence: true, length: { maximum: 5_000 }
  # Anchored at both ends. `\A` alone would accept
  # "https://ok.example\njavascript:alert(1)". Ruby's ^/$ and a bare \A match
  # per line, so a newline is enough to smuggle a second scheme past it.
  validates :repo_url, :demo_url, allow_blank: true,
            format: { with: %r{\Ahttps?://[^\s]+\z}i,
                      message: "must be a single http:// or https:// URL" }
  # Required everywhere except the way in, where a newcomer who has just decided
  # what to build has nothing to photograph yet. `ship!` saves in the default
  # context, so that draft still cannot reach a reviewer without an image.
  validates :screenshot, presence: true, unless: :the_work_only?

  validate :screenshot_must_be_an_image
  validate :submissions_must_be_unlocked

  scope :newest_first, -> { order(created_at: :desc) }

  # The screenshot is an attachment, so replacing it never shows up in
  # `saved_changes`. Noted here, while the pending change is still on the
  # record, and read back in `record_edit` after the save has happened.
  before_save { @screenshot_replaced = persisted? && attachment_changes.key?("screenshot") }

  after_update :record_edit

  # --- Handing it in -----------------------------------------------------

  # A draft can be shipped and a rejected project can be shipped again. One
  # that is already in the queue cannot be shipped twice, and an approved one is
  # finished.
  def shippable? = draft? || rejected?

  # True the first time only, so the timeline can say "reshipped" and mean it.
  def shipped_before? = events.where(kind: [ :shipped, :reshipped ]).exists?

  def ship!(actor:)
    return false unless shippable?

    transaction do
      kind = shipped_before? ? :reshipped : :shipped
      update!(status: :submitted, shipped_at: Time.current)
      events.create!(actor: actor, kind: kind, visibility: :shared)
    end
  end

  # --- Reviewing it ------------------------------------------------------

  # Only a submission that is actually in the queue can be decided, so two
  # reviewers landing on the same project cannot both record a verdict: the
  # second one's transaction finds it no longer submitted and is refused.
  def decidable? = submitted?

  # Approval says two things at once, to two audiences, and both are written
  # here rather than left to the caller to remember: the word the participant
  # gets, and the case the next reviewer to open this project will read.
  def approve!(reviewer:, message:, justification:)
    decide!(:approved, reviewer: reviewer, body: message, justification: justification)
  end

  # A rejection carries one text and it is not optional. Sending work back
  # without saying why is the single worst thing a review panel can do.
  def reject!(reviewer:, reason:)
    decide!(:rejected, reviewer: reviewer, body: reason)
  end

  def comment!(actor:, body:, internal:)
    events.create!(actor: actor, kind: :commented, body: body,
                   visibility: internal ? :internal : :shared)
  end

  # What the participant is allowed to read: their own submission's public
  # entries. Internal notes are the reviewers' workings and stay theirs.
  def shared_events = events.shared.includes(:actor)

  def owner_editable? = !approved?

  # Total counted Hackatime seconds across every linked project. Reads only
  # cached values. Refreshing is Hackatime::Refresher's job, so rendering a
  # page never blocks on the network.
  def counted_seconds = hackatime_links.sum(:counted_seconds)

  def counted_hours = (counted_seconds / 3600.0).round(1)

  # Safe to hand to image_tag. `attached?` alone is not: after a failed save
  # the upload is attached in memory with no blob row, and asking it for a URL
  # raises "Cannot get a signed_id for a new record".
  def screenshot_viewable? = screenshot.attachment&.persisted? || false

  # Set by the controller when an admin is acting, so admins can still fix a
  # submission after the deadline. Participants cannot.
  #
  # Single-use on purpose: it clears after the save it was set for, so a
  # long-lived object cannot carry an admin's bypass into a later, unrelated
  # write.
  attr_accessor :bypass_submission_lock

  after_save { self.bypass_submission_lock = false }

  private

  def decide!(verdict, reviewer:, body:, justification: nil)
    transaction do
      # `decidable?` is checked inside the transaction and against a locked
      # row, not in the controller: the check and the write have to be one
      # step or two reviewers deciding at once both pass it.
      lock!
      raise ActiveRecord::RecordInvalid, self unless decidable?

      # Reviewing is exactly what happens *after* a round closes, so a verdict
      # is not subject to the submission lock. Shipping still is: `ship!` does
      # not set this, so a participant cannot hand in past the deadline.
      self.bypass_submission_lock = true
      update!(status: verdict)
      events.create!(actor: reviewer, kind: verdict, body: body, visibility: :shared)
      # A second entry rather than a second field on the first, so nothing has
      # to decide at render time which half of a row a reader may see.
      events.create!(actor: reviewer, kind: :justified, body: justification,
                     visibility: :internal) if justification.present?
    end
  end

  # An edit, in the trail, in the reviewer's terms: which fields moved and what
  # they moved from. This is what makes "the repo URL changed after I rejected
  # it" visible instead of something a reviewer has to take on trust.
  #
  # Silent when nobody is behind the change. A console fix or a seed run has no
  # actor, and an entry attributed to nobody is worse than no entry: it reads as
  # the participant's doing.
  def record_edit
    return if Current.actor.blank?

    diff = saved_changes.slice(*TRAILED_FIELDS).transform_values do |(before, after)|
      { "from" => truncate_for_trail(before), "to" => truncate_for_trail(after) }
    end
    diff["screenshot"] = { "from" => nil, "to" => "replaced" } if @screenshot_replaced

    return if diff.empty?

    events.create!(actor: Current.actor, kind: :edited, visibility: :internal,
                   details: diff)
  end

  # The description can be five thousand characters and the trail is a summary,
  # not a second copy of the record. Enough to see what changed, not the whole
  # essay twice per edit.
  def truncate_for_trail(value) = value.presence && value.to_s.truncate(160)

  # The one context that judges a project on the work alone. Named for the
  # panel it belongs to, because that is the whole rule: these are the fields
  # `_work_fields` renders, and nothing outside it is being asked for yet.
  def the_work_only? = validation_context == :the_work

  # `presence` above catches a missing file; this catches a wrong one. Both
  # run at the model layer so a direct API call is checked too, not just the
  # form's `accept` attribute.
  def screenshot_must_be_an_image
    return unless screenshot.attached?

    unless screenshot.blob.content_type.in?(SCREENSHOT_TYPES)
      errors.add(:screenshot, "must be an image (PNG, JPEG, GIF, WebP or AVIF)")
    end

    if screenshot.blob.byte_size.to_i > SCREENSHOT_MAX_BYTES
      errors.add(:screenshot, "must be smaller than #{SCREENSHOT_MAX_BYTES / 1.megabyte}MB")
    end
  end

  # Enforced on the record, not just in the controller, so nothing can write
  # a submission while the round is closed, including console work and any
  # future API endpoint.
  def submissions_must_be_unlocked
    return if bypass_submission_lock
    return unless Setting.submissions_locked?

    errors.add(:base, Setting.current.default_locked_message)
  end
end
