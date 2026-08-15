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

  # --- Taken down, never gone --------------------------------------------
  #
  # Nothing here is ever permanently deleted. An admin can take a submission
  # down, and what that does is set a timestamp: it leaves the participant's
  # hands, stays in the admin's, and keeps whatever a ledger or an award points
  # at it pointing at something.
  #
  # `default_scope` rather than a `.kept` every caller has to remember, and the
  # reasoning is the same as `require_onboarding!`'s: a page added later should
  # be covered by default and have to opt out on purpose. The opt-out is
  # `Project.including_deleted`, which the admin area uses and nothing else
  # does. Getting this backwards means a screen written six months from now
  # shows a participant a submission that was taken down for a reason.
  scope :kept, -> { where(deleted_at: nil) }
  default_scope { kept }

  # `unscope` and not `unscoped`: the latter drops every condition it is
  # chained onto as well, so `project.events.unscoped` quietly becomes every
  # event in the table. This removes exactly the one clause it means to.
  scope :including_deleted, -> { unscope(where: :deleted_at) }
  scope :deleted, -> { including_deleted.where.not(deleted_at: nil) }

  # The queue: everything waiting, longest wait first. `shipped_at` and not
  # `created_at`, so a reship goes to the back of the line rather than to the
  # position it held before it was sent back.
  scope :awaiting_review, -> { submitted.order(:shipped_at) }
  scope :reviewed, -> { where(status: [ :approved, :rejected ]) }

  # Fields whose changes are worth a trail entry. A whitelist: `status` and
  # `shipped_at` move through the methods below, which write better entries.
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
  after_create :award_first_draft

  # --- Handing it in -----------------------------------------------------

  # A draft can be shipped and a rejected project can be shipped again. One
  # that is already in the queue cannot be shipped twice, and an approved one is
  # finished.
  def shippable? = (draft? || rejected?) && !deleted?

  # True the first time only, so the timeline can say "reshipped" and mean it.
  def shipped_before? = events.where(kind: [ :shipped, :reshipped ]).exists?

  def ship!(actor:)
    return false unless shippable?

    # No DM for shipping itself: the participant just pressed the button and is
    # looking at the page. A badge or a rank crossed by shipping has nothing
    # else carrying it, though, so that one sends for itself.
    Notices.standing_change(user, alone: true) do
      transaction do
        kind = shipped_before? ? :reshipped : :shipped
        update!(status: :submitted, shipped_at: Time.current)
        events.create!(actor: actor, kind: kind, visibility: :shared)
        # Paid to the owner and not to `actor`: an admin shipping on somebody's
        # behalf is still the owner's submission. Once per project, so a reship
        # after a rejection does not pay again. The coming back is what `revised`
        # already paid for, at the moment it was hardest to keep going.
        Award.grant!(user: user, kind: :shipped, source: self)
      end
    end

    true
  end

  # --- Reviewing it ------------------------------------------------------

  # Only a submission that is actually in the queue can be decided, so two
  # reviewers landing on the same project cannot both record a verdict: the
  # second one's transaction finds it no longer submitted and is refused.
  def decidable? = submitted? && !deleted?

  # Two audiences at once: the word the participant gets, and the case the
  # next reviewer to open this will read.
  def approve!(reviewer:, message:, justification:)
    decide!(:approved, reviewer: reviewer, body: message, justification: justification)
  end

  # A rejection carries one text and it is not optional. Sending work back
  # without saying why is the single worst thing a review panel can do.
  def reject!(reviewer:, reason:)
    decide!(:rejected, reviewer: reviewer, body: reason)
  end

  def comment!(actor:, body:, internal:)
    event = events.create!(actor: actor, kind: :commented, body: body,
                           visibility: internal ? :internal : :shared)

    # Answering the person reviewing your work is worth something, once per
    # submission. Once and not per-comment on purpose: a per-comment award pays
    # for typing, and the thing worth encouraging is replying at all rather than
    # letting a rejection sit.
    if actor == user && !internal
      Award.grant!(user: user, kind: :answered, source: self)
    end

    event
  end

  # What the participant is allowed to read: their own submission's public
  # entries. Internal notes are the reviewers' workings and stay theirs.
  def shared_events = events.shared.includes(:actor)

  def owner_editable? = !approved? && !deleted?

  # --- Taking one down ---------------------------------------------------

  def deleted? = deleted_at.present?

  # An approved submission is the end of the line and somebody was told it
  # counted. Nothing may make that not have happened, not an admin, not a
  # console, not a future endpoint, so the rule is on the record rather than
  # in the controller that happens to call it today.
  def deletable? = !approved?

  def delete_by!(actor:, reason: nil)
    return false unless deletable?

    transaction do
      # Taking a submission down is exactly the kind of thing that has to work
      # after a round closes, so the lock does not apply. Shipping still does.
      self.bypass_submission_lock = true
      update!(deleted_at: Time.current)
      events.create!(actor: actor, kind: :deleted, body: reason.presence,
                     visibility: :internal)
    end
    true
  end

  def restore_by!(actor:)
    return false unless deleted?

    transaction do
      self.bypass_submission_lock = true
      update!(deleted_at: nil)
      events.create!(actor: actor, kind: :restored, visibility: :internal)
    end
    true
  end

  # Total counted Hackatime seconds across every linked project. Reads only
  # cached values. Refreshing is Hackatime::Refresher's job, so rendering a
  # page never blocks on the network.
  def counted_seconds = hackatime_links.sum(:counted_seconds)

  def counted_hours = (counted_seconds / 3600.0).round(1)

  # Safe to hand to image_tag. `attached?` alone is not: after a failed save
  # the upload is attached in memory with no blob row, and asking it for a URL
  # raises "Cannot get a signed_id for a new record".
  def screenshot_viewable? = screenshot.attachment&.persisted? || false

  # Set by the controller when an admin is acting, so they can still fix a
  # submission after the deadline. Single-use: it clears after the save, so no
  # long-lived object carries the bypass into a later write.
  attr_accessor :bypass_submission_lock

  after_save { self.bypass_submission_lock = false }

  private

  def decide!(verdict, reviewer:, body:, justification: nil)
    # One decision, one DM. Whatever the verdict moved (a rank, a badge, two
    # badges) is composed into the same message rather than chasing it.
    extra = Notices.standing_change(user) { record_decision(verdict, reviewer, body, justification) }
    Notices.verdict(self, verdict: verdict, reason: body, extra: extra)
  end

  def record_decision(verdict, reviewer, body, justification)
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

      # Both verdicts pay. `approved` is the big one, but `revised` exists so
      # that the page carrying the bad news also carries something earned: a
      # rejection is the moment a participant is most likely to leave, and
      # "nothing you did counted" is not true and must not be what the screen
      # says. Once per project either way.
      Award.grant!(user: user, kind: verdict == :approved ? :approved : :revised,
                   source: self, actor: reviewer)
    end
  end

  # Which fields moved and what they moved from, so "the repo URL changed
  # after I rejected it" is visible rather than taken on trust.
  #
  # Silent with no actor: a console fix attributed to nobody reads as the
  # participant's doing, which is worse than no entry at all.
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

  # Starting something is worth standing, once, ever. `source: nil` is what
  # makes it once: the idempotence check matches on user and kind alone, so the
  # second project finds it already paid. Deliberately not once per project:
  # paying to press New would make the number measure clicks.
  def award_first_draft
    Award.grant!(user: user, kind: :drafted)
  end

  # The trail is a summary, not a second copy of a 5,000-character field.
  def truncate_for_trail(value) = value.presence && value.to_s.truncate(160)

  # The one context that judges a project on the work alone: exactly the
  # fields `_work_fields` renders, and nothing else asked for yet.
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
