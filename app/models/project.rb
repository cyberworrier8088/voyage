# frozen_string_literal: true

class Project < ApplicationRecord
  include Hours
  include AttachedMedia

  SCREENSHOT_TYPES = %w[image/png image/jpeg image/gif image/webp image/avif].freeze
  SCREENSHOT_MAX_BYTES = 10.megabytes

  belongs_to :user
  has_many :hackatime_links, dependent: :destroy
  has_many :hour_reviews, dependent: :destroy
  has_many :events, -> { oldest_first }, class_name: "ProjectEvent", dependent: :destroy,
           inverse_of: :project
  has_many :devlogs, -> { oldest_first }, dependent: :destroy, inverse_of: :project
  has_many :follower_follows, class_name: "Follow", as: :followable, dependent: :destroy
  has_many :project_comments, dependent: :destroy
  has_one_attached :screenshot

  accepts_nested_attributes_for :hackatime_links, allow_destroy: true

  attribute :high_quality, :boolean, default: false

  enum :status, { draft: 0, submitted: 1, rejected: 2, approved: 3 }, validate: true

  # Picked by the owner at ship time. Nil on anything shipped before the
  # question existed; `ship!` insists on an answer from here on.
  enum :project_type, { software: 0, hardware: 1 }, validate: { allow_nil: true }

  # Software only: what the demo runs on. Keys are what's stored.
  PLATFORMS = {
    "web" => "Web (playable in a browser)",
    "android" => "Android",
    "ios" => "iOS",
    "linux" => "Linux",
    "windows" => "Windows",
    "macos" => "macOS",
    "other" => "Other"
  }.freeze

  # Integrity is Joe's verdict on the tracked time, separate from a reviewer's
  # verdict on the work; both must pass before anything is paid. `unchecked`
  # covers drafts and anything shipped while the integration was off, and
  # does not block payment — nothing ran, so nothing failed.
  enum :integrity_status, { unchecked: 0, pending: 1, passed: 2, failed: 3 },
       prefix: :integrity, validate: true

  # Soft delete: `default_scope` so callers don't need `.kept` everywhere;
  # `including_deleted` opts out on purpose (used only by the admin area).
  scope :kept, -> { where(deleted_at: nil) }
  default_scope { kept }

  # `unscope`, not `unscoped` — `unscoped` drops every chained condition too.
  scope :including_deleted, -> { unscope(where: :deleted_at) }
  scope :deleted, -> { including_deleted.where.not(deleted_at: nil) }

  # Ordered by `shipped_at` so a reship goes to the back of the queue.
  # Flagged submissions are excluded — an admin's queue, not the reviewers'.
  scope :awaiting_review, -> { submitted.unflagged.order(:shipped_at) }
  scope :flagged, -> { where.not(flagged_at: nil).order(:flagged_at) }
  scope :unflagged, -> { where(flagged_at: nil) }
  scope :reviewed, -> { where(status: [ :approved, :rejected ]) }

  # Drafts are private to their owner and excluded — a submission enters the
  # review panel on ship, not on creation.
  scope :not_draft, -> { where.not(status: :draft) }

  # `status` and `shipped_at` are absent on purpose: they move through the
  # methods below, which write better entries.
  TRAILED_FIELDS = %w[title description repo_url demo_url].freeze

  validates :title, presence: true, length: { maximum: 120 }
  validates :description, presence: true, length: { maximum: 5_000 }
  # Anchored at both ends: see HttpUrl for why the \z is load-bearing.
  validates :repo_url, :demo_url, allow_blank: true,
            format: { with: HttpUrl::FORMAT, message: HttpUrl::MESSAGE }
  # Not required until `ship!` (context `:ship`) — nothing to photograph yet
  # during onboarding.
  validates :screenshot, presence: true, unless: :the_work_only?
  # Required only on ship (`on: :ship`), not on every save, so a submission
  # from before this rule existed can still be edited/reviewed without being
  # frozen by a validation it can't satisfy.
  validates :repo_url, :demo_url, presence: { message: "is needed to ship" }, on: :ship
  validates :project_type, presence: { message: "is needed to ship: software or hardware" }, on: :ship
  validate :platforms_must_be_known
  validate :software_must_name_a_platform, on: :ship
  before_validation { self.platforms = [] if hardware? }

  validates_attached_media :screenshot, types: SCREENSHOT_TYPES,
                           max_bytes: SCREENSHOT_MAX_BYTES,
                           type_message: "must be an image (PNG, JPEG, GIF, WebP or AVIF)",
                           size_message: "must be smaller than %{mb}MB"
  validate :submissions_must_be_unlocked
  validate :owner_must_not_have_aged_out, on: :create

  scope :newest_first, -> { order(created_at: :desc) }

  # An attachment swap never shows up in `saved_changes`, so it is noted here
  # while the pending change is still on the record.
  before_save { @screenshot_replaced = persisted? && attachment_changes.key?("screenshot") }

  after_update :record_edit
  after_create :grant_first_draft

  # --- Handing it in -----------------------------------------------------

  def shippable? = (draft? || rejected?) && !deleted?

  # What the public project page and anything writable on it (comments,
  # follows) key off: approved work on a visible profile.
  def publicly_viewable? = approved? && !deleted? && user.profile_visible?

  # Empty array means nothing missing; also drives whether the ship button renders.
  def missing_to_ship
    [ ("a repository URL" if repo_url.blank?), ("a demo URL" if demo_url.blank?) ].compact
  end

  def ready_to_ship? = shippable? && missing_to_ship.empty?

  def shipped_before? = events.where(kind: [ :shipped, :reshipped ]).exists?

  # One entry per ship, built from events (not stored): a ship is a
  # `shipped`/`reshipped` event, ending at the next verdict. `window_start`/
  # `window_end` bound the Hackatime window that ship's hours are read from.
  # `coins` is nil (not 0) when nothing has been paid yet.
  Ship = Data.define(:number, :shipped_at, :verdict, :decided_at, :reviewer, :message, :review,
                     :window_start, :window_end, :coins) do
    def decided? = verdict.present?
    def approved? = verdict.to_s == "approved"
  end

  def ship_history
    reviews = hour_reviews.index_by(&:id)
    ships = []

    events.reorder(:created_at, :id).each do |event|
      case event.kind.to_sym
      when :shipped, :reshipped
        # Window opens where the previous one closed; the first ship opens at
        # counting_start_on.
        opened = ships.last&.dig(:decided_at) || ships.last&.dig(:shipped_at) ||
                 user&.counting_start_on || created_at
        ships << { number: ships.size + 1, shipped_at: event.created_at, verdict: nil,
                   decided_at: nil, reviewer: nil, message: nil, review: nil,
                   window_start: opened, window_end: event.created_at }
      when :approved, :rejected
        current = ships.last
        next if current.nil? || current[:verdict].present?

        current.merge!(verdict: event.kind, decided_at: event.created_at, reviewer: event.actor,
                       message: event.body, review: reviews[event.details&.dig("hour_review_id")])
      when :reverted
        struck = ships.reverse_each.find { |attrs| attrs[:verdict].to_s == "approved" }
        struck&.merge!(verdict: :reverted)
      end
    end

    # Matched by ledger entry kind, not timestamp: seeded/imported rows all
    # carry the write time, not the event time, so backdated entries collide.
    # First ship gets the `shipped` entry, each later one a `reshipped`, in
    # order; the approval (idempotent) and its devlogs go to whichever ship
    # was approved.
    entries = ledger_entries.to_a
    reships = entries.select { |entry| entry.kind == "reshipped" }
    # Reversal rows ride along so a clawed-then-repaid approval nets right.
    settled = entries.select do |entry|
      %w[approved devlogged approval_reversed devlog_reversed].include?(entry.kind)
    end
    approval = ships.find { |attrs| attrs[:verdict].to_s == "approved" }

    ships.map.with_index do |attrs, i|
      paid = [ i.zero? ? entries.find { |entry| entry.kind == "shipped" } : reships[i - 1] ].compact
      paid.concat(settled) if attrs.equal?(approval)
      Ship.new(**attrs, coins: paid.any? ? paid.sum(&:coins) : nil)
    end
  end

  # Blank platforms are dropped so an unticked form posts nothing rather than "".
  def platforms=(value)
    super(Array(value).map(&:to_s).reject(&:blank?).uniq)
  end

  def platform_labels = platforms.map { |key| PLATFORMS.fetch(key, key) }

  # `tags` is what the ship form posted (project_type and platforms); nil
  # keeps whatever a previous ship recorded.
  def ship!(actor:, tags: nil)
    return false unless shippable?
    # Gated on the owner, not `actor`: an admin shipping on someone's behalf
    # is still handing in that person's work.
    return false unless user.can_ship?

    # No DM for shipping itself — they're already looking at the page.
    Notices.standing_change(user, alone: true) do
      transaction do
        kind = shipped_before? ? :reshipped : :shipped
        assign_attributes(tags.to_h.with_indifferent_access.slice(:project_type, :platforms))
        assign_attributes(status: :submitted, shipped_at: Time.current)
        save!(context: :ship)
        events.create!(actor: actor, kind: kind, visibility: :shared)
        # Paid to the owner, not `actor` — an admin shipping on someone's
        # behalf still pays that person.
        LedgerEntry.grant!(user: user, kind: kind, source: self)
      end
    end

    # Run outside the transaction — not part of what shipping means, but the
    # refresh is what makes the hours a reviewer sees the hours at hand-in.
    HackatimeRefreshJob.perform_later(id)
    FraudSubmissionJob.perform_later(id)
    Campaigns::Progress.record!(user: user, kind: :ship_project, subject: self)

    true
  end

  # --- Reviewing it ------------------------------------------------------

  # Checked again inside the locked transaction below, so two reviewers cannot
  # both record a verdict.
  def decidable? = submitted? && !deleted?

  # `message` is what the participant reads; `justification` is internal.
  # `high_quality` is the reviewer saying the work was good rather than merely
  # finished, and it is what a gem is paid for.
  # `details` rides on the approved event: for a hardware submission, which
  # checks the reviewer confirmed (see ReviewDecision::HARDWARE_CHECKS).
  def approve!(reviewer:, message:, justification:, hours: nil, high_quality: false, details: {})
    decide!(:approved, reviewer: reviewer, body: message, justification: justification,
            hours: hours, high_quality: high_quality, details: details)
  end

  # The reason is not optional: work never goes back unexplained.
  def reject!(reviewer:, reason:)
    decide!(:rejected, reviewer: reviewer, body: reason)
  end

  # --- The hours it is approved for --------------------------------------

  def tracked_seconds = hackatime_links.sum(&:counted_seconds)

  # Links Hackatime hasn't answered for count as zero, not a blocker.
  def ai_tracked_seconds = hackatime_links.sum { |link| link.ai_seconds.to_i }

  def ai_split_known? = hackatime_links.any? { |link| link.ai_seconds.present? }

  # High-water marks of what's already been reviewed, so a reship can't be
  # paid twice for the same time.
  def reviewed_seconds = hour_reviews.maximum(:tracked_seconds).to_i
  def reviewed_ai_seconds = hour_reviews.maximum(:ai_seconds).to_i

  # Live rounds only: a reverted round's hours no longer count as approved,
  # though its tracked_seconds still hold the high-water mark above.
  def approved_seconds = hour_reviews.live.sum(:approved_seconds)
  def approved_hours = hours(approved_seconds)

  # Summed in Ruby, not SQL — window is derived from two review columns, not a column itself.
  def reviewed_window_seconds = hour_reviews.sum(&:window_seconds)
  def reviewed_window_hours = hours(reviewed_window_seconds)

  def tracked_hours = hours(tracked_seconds)

  def last_hour_review = hour_reviews.newest_first.first

  # Unsaved preview of the next review round, pre-filled with the computed answer.
  def next_hour_review(reviewer: nil, ai_reduced: true)
    # `HourReview.new`, not `hour_reviews.new` — the latter would autosave via
    # any later `update!` on the project.
    review = HourReview.new(
      project: self, reviewer: reviewer,
      tracked_seconds: tracked_seconds, previous_tracked_seconds: reviewed_seconds,
      ai_seconds: ai_tracked_seconds, previous_ai_seconds: reviewed_ai_seconds,
      ai_reduced: ai_reduced
    )
    review.recompute
    review.approved_seconds = review.computed_seconds
    review
  end

  # --- The integrity check -----------------------------------------------

  # Only moves an unchecked submission — a reship keeps an answer already returned.
  def integrity_check_sent!(fraud_id)
    attrs = { fraud_project_id: fraud_id.presence }.compact
    attrs[:integrity_status] = :pending if integrity_unchecked?
    return if attrs.empty?

    update_columns(**attrs, updated_at: Time.current)
  end

  # Waiting on Joe, or turned down by it. Either way nothing is paid.
  def integrity_blocking? = integrity_pending? || integrity_failed?

  def reward_released? = released_at.present?

  # Devlog payouts are gathered separately: their ledger entry names the
  # devlog, not the submission, as source.
  def ledger_entries
    LedgerEntry.where(source: self)
               .or(LedgerEntry.where(kind: [ :devlogged, :devlog_reversed ], source: devlogs))
               .order(:created_at)
  end

  # nil (not 0) distinguishes "nothing paid yet" from "paid, totaling zero".
  def paid_coins
    paid = ledger_entries.pluck(:coins)
    paid.sum if paid.any?
  end

  # `at` is Joe's timestamp, not ours — records when the decision was made.
  def record_integrity!(passed:, trust_score: nil, reason: nil, at: nil)
    self.bypass_submission_lock = true
    update!(integrity_status: passed ? :passed : :failed,
            integrity_trust_score: trust_score,
            integrity_reason: reason.presence,
            integrity_checked_at: at || Time.current)

    if passed
      release_reward! || Notices.integrity_passed(self)
    else
      # Straight to the admins' queue rather than a rejection: a low trust
      # score is a reason to look, and the person who looks is an admin.
      flag_for_failed_integrity!
    end
  end

  # Called from both the verdict and the integrity webhook, whichever finishes
  # last. `announce: false` when the caller is already sending its own DM.
  def release_reward!(announce: true)
    return false unless approved? && !integrity_blocking? && !reward_released?

    return grant_release!.present? unless announce

    entry = nil
    extra = Notices.standing_change(user) { entry = grant_release! }
    return false if entry.nil?

    Notices.released(self, coins: entry.coins, gems: gems_released, extra: extra)
    true
  end

  # An admin taking an approval back after the second pass. Status returns to
  # rejected (editable, reshippable, off the public pages); the story lives on
  # the `reverted` event, whose body is what the submitter reads. Every live
  # reward entry is negated. The reverted HourReview row is kept, so the next
  # round's window counts only time tracked since this review.
  def revert!(actor:, reason:)
    raise ArgumentError, "a revert needs a reason" if reason.blank?

    review = nil
    reversals = []
    done = false
    extra = Notices.standing_change(user) do
      transaction do
        lock!
        next unless approved?

        self.bypass_submission_lock = true
        update!(status: :rejected, high_quality: false, released_at: nil)

        review = hour_reviews.live.newest_first.first
        review&.update!(reverted_at: Time.current, reverted_by_id: actor.id)

        # All generations are offered; reverse! no-ops on already-reversed
        # rows, so only live ones produce a reversal.
        grants = LedgerEntry.where(user: user, kind: [ :approved, :high_quality ], source: self)
                            .or(LedgerEntry.where(user: user, kind: :devlogged, source: devlogs))
        reversals = grants.filter_map { |entry| LedgerEntry.reverse!(entry, actor: actor, reason: reason) }

        events.create!(actor: actor, kind: :reverted, visibility: :shared, body: reason,
                       details: { "reviewer_id" => review&.reviewer_id,
                                  "hour_review_id" => review&.id,
                                  "clawed_coins" => -reversals.sum(&:coins),
                                  "clawed_gems" => -reversals.sum(&:gems) })
        AdminAction.record(actor: actor, target: self, action: "project.revert",
                           changes: { "reason" => reason })
        done = true
      end
    end
    return false unless done

    Notices.reverted(self, reason: reason, coins: -reversals.sum(&:coins),
                     gems: -reversals.sum(&:gems), extra: extra)
    if review&.exported?
      ErrorReport.record(source: "project.revert", subject: self,
                         message: "Reverted round was already exported to Airtable as " \
                                  "#{review.airtable_record_id}; the external row needs manual cleanup.")
    end
    true
  end

  # --- Escalating it -----------------------------------------------------

  def flagged? = flagged_at.present?

  # Only an admin decides a flagged submission. Everything else a reviewer can
  # do to it, commenting and reading, is unchanged.
  def decidable_by?(user) = decidable? && (!flagged? || !!user&.admin?)

  # Not a verdict — status doesn't move, participant isn't told.
  def flag!(actor:, body:)
    # `ProjectEvent.new`, not `events.new` — avoids autosave via the `update!` below.
    event = ProjectEvent.new(project: self, actor: actor, kind: :flagged,
                             visibility: :internal, body: body)
    return false unless event.valid?

    transaction do
      self.bypass_submission_lock = true # flagging/unflagging works after a round closes too
      update!(flagged_at: Time.current)
      event.save!
    end

    true
  end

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

  def shared_events = events.shared.includes(:actor)

  def devloggable? = !approved? && !deleted?

  # Anchored on the last verdict, not `shipped_at` — a devlog written before a
  # reship is still unanswered work for this round.
  def devlogs_this_round
    since = last_decided_at
    since.present? ? devlogs.where(created_at: since..) : devlogs
  end

  # What a reviewer still owes an answer on before they can decide this.
  def devlogs_awaiting_review = devlogs_this_round.pending

  def last_decided_at = events.where(kind: [ :approved, :rejected ]).maximum(:created_at)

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

  # Cached values only (refreshed by Hackatime::Refresher). `sum(&:...)`, not
  # `sum(:...)` — the latter's SQL SUM ignores `includes(:hackatime_links)`,
  # costing one query per row.
  def counted_seconds = hackatime_links.sum(&:counted_seconds)

  def counted_hours = hours(counted_seconds)

  # `attached?` alone isn't safe for image_tag: after a failed save the
  # upload is attached in memory with no blob row, and its URL raises.
  def screenshot_viewable? = screenshot.attachment&.persisted? || false

  # Nil until Active Storage's analyse job runs, or for an unreadable blob —
  # used to reserve layout space before the image loads.
  def screenshot_box
    return nil unless screenshot_viewable?

    box = screenshot.blob.metadata.values_at("width", "height")
    box.all? { |side| side.to_i.positive? } ? box : nil
  end

  # Single-use flag, cleared after every save so it can't leak into a later write.
  attr_accessor :bypass_submission_lock

  after_save { self.bypass_submission_lock = false }

  private

  def decide!(verdict, reviewer:, body:, justification: nil, hours: nil, high_quality: false,
              details: {})
    extra = Notices.standing_change(user) do
      record_decision(verdict, reviewer, body, justification, hours, high_quality, details)
    end
    # Anchor points the DM at the reviewer's words, not the top of the page.
    entry = events.shared.where(kind: verdict).last
    Notices.verdict(self, verdict: verdict, reason: body, extra: extra, anchor: entry&.anchor)
  end

  def record_decision(verdict, reviewer, body, justification, hours = nil, high_quality = false,
                      details = {})
    transaction do
      # Locked, not just checked in the controller — check+write must be one
      # step or two reviewers can both pass it.
      lock!
      raise ActiveRecord::RecordInvalid, self unless decidable?

      self.bypass_submission_lock = true # verdicts skip the lock; ship! doesn't
      update!(status: verdict, high_quality: verdict == :approved && !!high_quality)

      # Written before the verdict event since events are immutable once saved
      # and the verdict names which round it approved.
      review = record_hours(hours, reviewer) if verdict == :approved && hours.present?

      details = details.to_h.stringify_keys
      details["hour_review_id"] = review.id if review
      events.create!(actor: reviewer, kind: verdict, body: body, visibility: :shared,
                     details: details.presence)
      events.create!(actor: reviewer, kind: :justified, body: justification,
                     visibility: :internal) if justification.present?
    end

    # Outside the transaction: an approval pays only once integrity has also
    # passed; if not yet, the webhook pays it later.
    release_reward!(announce: false) if verdict == :approved
  end

  # `review` is the unsaved HourReview the form built.
  def record_hours(review, reviewer)
    review.project = self
    review.reviewer ||= reviewer
    review.recompute if review.computed_seconds.zero?
    review.save!

    events.create!(actor: reviewer, kind: :hours, visibility: :internal,
                   body: hours_entry_body(review))
    review
  end

  def hours_entry_body(review)
    lines = [ "Approved for #{review.approved_hours}h of #{review.window_hours}h tracked this ship." ]

    if review.window_ai_seconds.positive?
      lines << if review.ai_reduced
        "#{review.window_ai_hours}h of that is AI coding, counted at a third, " \
        "so #{review.ai_deduction_hours}h came off."
      else
        "#{review.window_ai_hours}h of that is AI coding, counted in full: the " \
        "reduction was switched off."
      end
    end

    lines << "Adjusted from #{review.computed_hours}h: #{review.justification}" if review.adjusted?
    lines.join(" ")
  end

  # Read off the ledger, not assumed from `high_quality?`, so a re-release
  # that paid nothing new reports nothing new.
  def gems_released
    LedgerEntry.where(user: user, kind: [ :high_quality, :quality_reversed ], source: self)
               .sum(:gems)
  end

  # Nil when somebody else (verdict vs. webhook race) got there first.
  def grant_release!
    entry = transaction do
      lock! # re-checked under lock — verdict, webhook, and a revert can race here
      next if reward_released? || !approved? || integrity_blocking?

      self.bypass_submission_lock = true
      update!(released_at: Time.current)
      # Paid at release, not when counted — idempotent so a devlog already
      # paid by a late approval isn't paid twice.
      devlogs.approved.each(&:pay!)
      paid = LedgerEntry.grant!(user: user, kind: :approved, source: self)
      LedgerEntry.grant!(user: user, kind: :high_quality, source: self) if high_quality?
      paid
    end

    export_hours! if entry
    entry
  end

  def export_hours!
    review = last_hour_review
    return if review.nil? || review.exported?

    YswsExportJob.perform_later(review.id)
  end

  # actor: nil — Joe (the integrity check) isn't a person.
  def flag_for_failed_integrity!
    return if flagged?

    body = [ "The integrity check did not pass.",
             ("Trust score #{integrity_trust_score}." if integrity_trust_score),
             integrity_reason.presence ].compact.join(" ")

    flag!(actor: nil, body: body)
  end

  # No entry at all when there's no Current.actor (e.g. a console fix) — an
  # edit attributed to nobody would misleadingly read as the owner's.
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

  # `source: nil` — idempotence matches on user+kind alone, so this pays once
  # ever, not once per project.
  def grant_first_draft
    LedgerEntry.grant!(user: user, kind: :first_project_created)
  end

  def truncate_for_trail(value) = value.presence && value.to_s.truncate(160)

  def platforms_must_be_known
    unknown = platforms - PLATFORMS.keys
    errors.add(:platforms, "has options that don't exist: #{unknown.join(', ')}") if unknown.any?
  end

  def software_must_name_a_platform
    return unless software? && platforms.empty?

    errors.add(:platforms, "is needed to ship: pick at least one")
  end

  def the_work_only? = validation_context == :the_work

  # `on: :create` only — someone who aged out mid-round can still finish and
  # ship what they already started.
  def owner_must_not_have_aged_out
    return if user.nil? || user.can_start_projects?

    errors.add(:base, "You're over 18, so you can't start new projects. " \
                      "You can still finish and submit what you've started.")
  end

  # Enforced on the model, not just the controller, so console work and future
  # API endpoints are covered too.
  def submissions_must_be_unlocked
    return if bypass_submission_lock
    return unless Setting.submissions_locked?

    errors.add(:base, Setting.current.default_locked_message)
  end
end
