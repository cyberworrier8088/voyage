# frozen_string_literal: true

class Project < ApplicationRecord
  SCREENSHOT_TYPES = %w[image/png image/jpeg image/gif image/webp image/avif].freeze
  SCREENSHOT_MAX_BYTES = 10.megabytes

  belongs_to :user
  has_many :hackatime_links, dependent: :destroy
  has_many :events, -> { oldest_first }, class_name: "ProjectEvent", dependent: :destroy,
           inverse_of: :project
  has_one_attached :screenshot

  accepts_nested_attributes_for :hackatime_links, allow_destroy: true

  # `rejected` is not terminal: it is the project back in the owner's hands with
  # the reason attached, which is why one `ship!` serves every ship.
  enum :status, { draft: 0, submitted: 1, rejected: 2, approved: 3 }, validate: true

  # --- Taken down, never gone --------------------------------------------
  #
  # Nothing is ever permanently deleted; taking one down sets a timestamp.
  # `default_scope` rather than a `.kept` every caller has to remember, so a
  # page added later is covered by default and has to opt out on purpose with
  # `including_deleted`, which only the admin area uses.
  scope :kept, -> { where(deleted_at: nil) }
  default_scope { kept }

  # `unscope` and not `unscoped`: the latter drops every condition it is
  # chained onto as well, so `project.events.unscoped` quietly becomes every
  # event in the table. This removes exactly the one clause it means to.
  scope :including_deleted, -> { unscope(where: :deleted_at) }
  scope :deleted, -> { including_deleted.where.not(deleted_at: nil) }

  # `shipped_at` and not `created_at`, so a reship goes to the back of the line.
  # Flagged submissions are out of it: they are an admin's to deal with, and
  # leaving them in the standard queue means two reviewers reading the same
  # thing and neither of them able to finish it.
  scope :awaiting_review, -> { submitted.unflagged.order(:shipped_at) }
  scope :flagged, -> { where.not(flagged_at: nil).order(:flagged_at) }
  scope :unflagged, -> { where(flagged_at: nil) }
  scope :reviewed, -> { where(status: [ :approved, :rejected ]) }

  # `status` and `shipped_at` are absent on purpose: they move through the
  # methods below, which write better entries.
  TRAILED_FIELDS = %w[title description repo_url demo_url].freeze

  validates :title, presence: true, length: { maximum: 120 }
  validates :description, presence: true, length: { maximum: 5_000 }
  # Anchored at both ends. `\A` alone would accept
  # "https://ok.example\njavascript:alert(1)". Ruby's ^/$ and a bare \A match
  # per line, so a newline is enough to smuggle a second scheme past it.
  validates :repo_url, :demo_url, allow_blank: true,
            format: { with: %r{\Ahttps?://[^\s]+\z}i,
                      message: "must be a single http:// or https:// URL" }
  # Required everywhere except onboarding, where there is nothing to photograph
  # yet. `ship!` saves in the default context, so a reviewer still never sees a
  # submission without an image.
  validates :screenshot, presence: true, unless: :the_work_only?

  validate :screenshot_must_be_an_image
  validate :submissions_must_be_unlocked

  scope :newest_first, -> { order(created_at: :desc) }

  # An attachment swap never shows up in `saved_changes`, so it is noted here
  # while the pending change is still on the record.
  before_save { @screenshot_replaced = persisted? && attachment_changes.key?("screenshot") }

  after_update :record_edit
  after_create :grant_first_draft

  # --- Handing it in -----------------------------------------------------

  def shippable? = (draft? || rejected?) && !deleted?

  def shipped_before? = events.where(kind: [ :shipped, :reshipped ]).exists?

  def ship!(actor:)
    return false unless shippable?

    # No DM for shipping itself: they just pressed the button and are looking
    # at the page. A rank or badge it crossed has nothing else carrying it.
    Notices.standing_change(user, alone: true) do
      transaction do
        kind = shipped_before? ? :reshipped : :shipped
        update!(status: :submitted, shipped_at: Time.current)
        events.create!(actor: actor, kind: kind, visibility: :shared)
        # Paid to the owner and not `actor`: an admin shipping on somebody's
        # behalf is still their submission. A reship pays its own kind, so
        # reworking something a reviewer sent back is paid for once.
        LedgerEntry.grant!(user: user, kind: kind, source: self)
      end
    end

    true
  end

  # --- Reviewing it ------------------------------------------------------

  # Checked again inside the locked transaction below, so two reviewers cannot
  # both record a verdict.
  def decidable? = submitted? && !deleted?

  # `message` is what the participant reads; `justification` is internal.
  def approve!(reviewer:, message:, justification:)
    decide!(:approved, reviewer: reviewer, body: message, justification: justification)
  end

  # The reason is not optional: work never goes back unexplained.
  def reject!(reviewer:, reason:)
    decide!(:rejected, reviewer: reviewer, body: reason)
  end

  # --- Escalating it -----------------------------------------------------

  def flagged? = flagged_at.present?

  # Only an admin decides a flagged submission. Everything else a reviewer can
  # do to it — commenting, reading — is unchanged.
  def decidable_by?(user) = decidable? && (!flagged? || !!user&.admin?)

  # Not a verdict: the status does not move and the participant is told
  # nothing. It changes which queue the submission sits in and who may finish
  # it, and the reason is internal because the audience is the admin.
  def flag!(actor:, body:)
    # Built off ProjectEvent and not `events.new`: a new record on a loaded
    # association is autosaved by the `update!` below, and the event is
    # readonly the moment it is persisted.
    event = ProjectEvent.new(project: self, actor: actor, kind: :flagged,
                             visibility: :internal, body: body)
    return false unless event.valid?

    transaction do
      # Reviewing carries on after a round closes, so the lock does not apply.
      self.bypass_submission_lock = true
      update!(flagged_at: Time.current)
      event.save!
    end

    true
  end

  # Back into the standard queue, with the admin's word on why in the record.
  def unflag!(actor:, body:)
    event = ProjectEvent.new(project: self, actor: actor, kind: :unflagged,
                             visibility: :internal, body: body)
    return false unless event.valid?

    transaction do
      self.bypass_submission_lock = true
      update!(flagged_at: nil)
      event.save!
    end

    true
  end

  def comment!(actor:, body:, internal:)
    event = events.create!(actor: actor, kind: :commented, body: body,
                           visibility: internal ? :internal : :shared)

    event
  end

  # Internal notes are the reviewers' workings and stay theirs.
  def shared_events = events.shared.includes(:actor)

  def owner_editable? = !approved? && !deleted?

  # --- Taking one down ---------------------------------------------------

  def deleted? = deleted_at.present?

  # An approved submission was announced as counting, so nothing may unmake it,
  # which is why the rule lives on the record rather than in a controller.
  def deletable? = !approved?

  def delete_by!(actor:, reason: nil)
    return false unless deletable?

    transaction do
      # Has to work after a round closes, so the lock does not apply here.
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

  # Cached values only. Refreshing is Hackatime::Refresher's job, so rendering
  # never blocks on the network.
  def counted_seconds = hackatime_links.sum(:counted_seconds)

  def counted_hours = (counted_seconds / 3600.0).round(1)

  # `attached?` alone is not safe for image_tag: after a failed save the upload
  # is attached in memory with no blob row, and asking for a URL raises.
  def screenshot_viewable? = screenshot.attachment&.persisted? || false

  # `[width, height]` for a screenshot Active Storage has already looked at, so
  # a page can reserve the space before the image arrives instead of jumping
  # when it does. Nil until the analyse job has run, and nil for a blob it
  # could not read, which is why both numbers are checked rather than assumed
  # to arrive together.
  def screenshot_box
    return nil unless screenshot_viewable?

    box = screenshot.blob.metadata.values_at("width", "height")
    box.all? { |side| side.to_i.positive? } ? box : nil
  end

  # Single-use: cleared after the save, so no long-lived object carries the
  # bypass into a later write.
  attr_accessor :bypass_submission_lock

  after_save { self.bypass_submission_lock = false }

  private

  def decide!(verdict, reviewer:, body:, justification: nil)
    # One decision, one DM: whatever the verdict moved rides along with it.
    extra = Notices.standing_change(user) { record_decision(verdict, reviewer, body, justification) }
    Notices.verdict(self, verdict: verdict, reason: body, extra: extra)
  end

  def record_decision(verdict, reviewer, body, justification)
    transaction do
      # Checked against a locked row, not in the controller: the check and the
      # write have to be one step or two reviewers both pass it.
      lock!
      raise ActiveRecord::RecordInvalid, self unless decidable?

      # Reviewing happens after a round closes, so verdicts skip the lock.
      # `ship!` does not set this, so nobody can ship past the deadline.
      self.bypass_submission_lock = true
      update!(status: verdict)
      events.create!(actor: reviewer, kind: verdict, body: body, visibility: :shared)
      # A second entry rather than a field on the first, so nothing has to
      # decide at render time which half of a row a reader may see.
      events.create!(actor: reviewer, kind: :justified, body: justification,
                     visibility: :internal) if justification.present?

      # Only an approval pays. A rejection is paid for by the reship that
      # answers it, which is the work the verdict actually asked for.
      LedgerEntry.grant!(user: user, kind: :approved, source: self,
                   actor: reviewer) if verdict == :approved
    end
  end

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

  # `source: nil` is what makes this once ever rather than once per project:
  # the idempotence check matches on user and kind alone. Paying per project
  # would make the number measure clicks.
  def grant_first_draft
    LedgerEntry.grant!(user: user, kind: :first_project_created)
  end

  def truncate_for_trail(value) = value.presence && value.to_s.truncate(160)

  # The context that judges a project on the fields `_work_fields` renders.
  def the_work_only? = validation_context == :the_work

  # At the model layer so a direct API call is checked too, not just the form's
  # `accept` attribute.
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
