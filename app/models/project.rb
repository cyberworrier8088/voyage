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
  has_one_attached :screenshot

  accepts_nested_attributes_for :hackatime_links, allow_destroy: true

  # `rejected` is not terminal: it is the project back in the owner's hands with
  # the reason attached, which is why one `ship!` serves every ship.
  attribute :high_quality, :boolean, default: false

  enum :status, { draft: 0, submitted: 1, rejected: 2, approved: 3 }, validate: true

  # The other half of a verdict. Joe reads the Hackatime time tracked against a
  # submission and says whether it is legitimate; a reviewer reads the work.
  # Nothing is paid until both have answered, which is why this is a column on
  # the submission rather than something the review panel holds.
  #
  # `unchecked` is the state of everything that never went to Joe at all: a
  # draft, or any submission shipped while the integration is switched off. It
  # does not hold a reward back, because a check nobody is running is not a
  # check somebody failed.
  enum :integrity_status, { unchecked: 0, pending: 1, passed: 2, failed: 3 },
       prefix: :integrity, validate: true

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

  # Everything the review panel may see. Drafts are nobody's business but their
  # owner's: a submission enters this panel when it is shipped, not when it is
  # started, and a draft's id cannot be guessed into view.
  scope :not_draft, -> { where.not(status: :draft) }

  # `status` and `shipped_at` are absent on purpose: they move through the
  # methods below, which write better entries.
  TRAILED_FIELDS = %w[title description repo_url demo_url].freeze

  validates :title, presence: true, length: { maximum: 120 }
  validates :description, presence: true, length: { maximum: 5_000 }
  # Anchored at both ends: see HttpUrl for why the \z is load-bearing.
  validates :repo_url, :demo_url, allow_blank: true,
            format: { with: HttpUrl::FORMAT, message: HttpUrl::MESSAGE }
  # Required everywhere except onboarding, where there is nothing to photograph
  # yet. `ship!` saves in the `:ship` context, which runs this too, so a reviewer
  # still never sees a submission without an image.
  validates :screenshot, presence: true, unless: :the_work_only?
  # Both links, and only at the moment of handing it in: a draft is somewhere to
  # keep the work before it has either. At the point of shipping they are not
  # optional. Joe refuses a submission with no code link, and a reviewer with no
  # demo has nothing to open, so a ship without both is a submission that cannot
  # get through its own review.
  #
  # On the transition rather than on every save, so a submission from before this
  # rule can still be edited, reviewed and paid rather than being frozen by a
  # validation it cannot satisfy.
  validates :repo_url, :demo_url, presence: { message: "is needed to ship" }, on: :ship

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

  # What `ship!` would refuse, in the words the page uses to ask for it. Empty
  # when there is nothing missing, so it doubles as the question the ship button
  # asks before it draws itself.
  def missing_to_ship
    [ ("a repository URL" if repo_url.blank?), ("a demo URL" if demo_url.blank?) ].compact
  end

  def ready_to_ship? = shippable? && missing_to_ship.empty?

  def shipped_before? = events.where(kind: [ :shipped, :reshipped ]).exists?

  # One entry per time this was handed in, oldest first, each with whatever was
  # decided about it.
  #
  # Built from the history rather than stored, because the history is already
  # the record: a ship is a `shipped` or `reshipped` entry, and it ends at the
  # first verdict after it. The hours ride on the verdict entry, which carries
  # the id of the `HourReview` the approval saved.
  # `window_start` and `window_end` are the stretch of time the ship's hours
  # come out of: from the verdict on the ship before it to the moment this one
  # was handed in. They address the heartbeats a reviewer is looking at, which
  # is what the Telescreen link is filtered by.
  # `coins` is what the ledger paid out between this ship and the next, or nil
  # when nothing was paid at all — a submission still waiting has not been
  # given nothing, it has not been answered.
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
        # The window opens where the previous one closed, and on the first ship
        # at the date the participant's time started counting.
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
      end
    end

    # Which ship a coin belongs to, read off the kind rather than the clock.
    # Timestamps look like the obvious answer and are not: seeded and imported
    # rows carry the moment they were written, not the moment they describe, so
    # every entry on a backdated submission sits in the same instant.
    #
    # The first ship is paid `shipped` and each one after it a `reshipped`, in
    # order. The approval pays once for the whole submission — `grant!` is
    # idempotent on `approved` — so it and the devlogs it settled go to the
    # first ship that was approved, wherever in the history that is.
    entries = ledger_entries.to_a
    reships = entries.select { |entry| entry.kind == "reshipped" }
    settled = entries.select { |entry| %w[approved devlogged].include?(entry.kind) }
    approval = ships.find { |attrs| attrs[:verdict].to_s == "approved" }

    ships.map.with_index do |attrs, i|
      paid = [ i.zero? ? entries.find { |entry| entry.kind == "shipped" } : reships[i - 1] ].compact
      paid.concat(settled) if attrs.equal?(approval)
      Ship.new(**attrs, coins: paid.any? ? paid.sum(&:coins) : nil)
    end
  end

  def ship!(actor:)
    return false unless shippable?

    # No DM for shipping itself: they just pressed the button and are looking
    # at the page. A rank or badge it crossed has nothing else carrying it.
    Notices.standing_change(user, alone: true) do
      transaction do
        kind = shipped_before? ? :reshipped : :shipped
        assign_attributes(status: :submitted, shipped_at: Time.current)
        save!(context: :ship)
        events.create!(actor: actor, kind: kind, visibility: :shared)
        # Paid to the owner and not `actor`: an admin shipping on somebody's
        # behalf is still their submission. A reship pays its own kind, so
        # reworking something a reviewer rejected is paid for once.
        LedgerEntry.grant!(user: user, kind: kind, source: self)
      end
    end

    # After the transaction, and neither is part of what shipping means: a
    # submission that never reaches Joe is still shipped.
    #
    # The refresh is what makes the hours a reviewer approves the hours at hand
    # -in. Nothing else refreshes between the participant last saving the page
    # and a reviewer opening it, and the number is now what gets paid.
    HackatimeRefreshJob.perform_later(id)
    FraudSubmissionJob.perform_later(id)

    true
  end

  # --- Reviewing it ------------------------------------------------------

  # Checked again inside the locked transaction below, so two reviewers cannot
  # both record a verdict.
  def decidable? = submitted? && !deleted?

  # `message` is what the participant reads; `justification` is internal.
  # `high_quality` is the reviewer saying the work was good rather than merely
  # finished, and it is what a gem is paid for.
  def approve!(reviewer:, message:, justification:, hours: nil, high_quality: false)
    decide!(:approved, reviewer: reviewer, body: message, justification: justification,
            hours: hours, high_quality: high_quality)
  end

  # The reason is not optional: work never goes back unexplained.
  def reject!(reviewer:, reason:)
    decide!(:rejected, reviewer: reviewer, body: reason)
  end

  # --- The hours it is approved for --------------------------------------

  # What Hackatime says right now, across every linked project.
  def tracked_seconds = hackatime_links.sum(&:counted_seconds)

  # AI-coded seconds inside that, as far as Hackatime will say. Links it has
  # never answered for count as zero rather than blocking the sum; whether the
  # split is known at all is `ai_split_known?`.
  def ai_tracked_seconds = hackatime_links.sum { |link| link.ai_seconds.to_i }

  def ai_split_known? = hackatime_links.any? { |link| link.ai_seconds.present? }

  # The high-water marks of what review has already covered. A round only ever
  # looks at the hours above these, so a reship cannot be paid twice for time
  # an earlier round already approved, or re-approved for time an earlier
  # round deliberately took off.
  def reviewed_seconds = hour_reviews.maximum(:tracked_seconds).to_i
  def reviewed_ai_seconds = hour_reviews.maximum(:ai_seconds).to_i

  # Everything every ship has approved, which is what the programme owes.
  def approved_seconds = hour_reviews.sum(:approved_seconds)
  def approved_hours = hours(approved_seconds)

  # Every window every ship was decided on, added up. Summed in Ruby because a
  # window is the difference between two of a review's columns rather than a
  # column of its own.
  def reviewed_window_seconds = hour_reviews.sum(&:window_seconds)
  def reviewed_window_hours = hours(reviewed_window_seconds)

  def tracked_hours = hours(tracked_seconds)

  def last_hour_review = hour_reviews.newest_first.first

  # The round a reviewer is about to fill in: the window since the last one,
  # with the AI rule already applied and the box pre-filled with the answer.
  # Not saved, so the review page can render it on every load.
  def next_hour_review(reviewer: nil, ai_reduced: true)
    # Built off HourReview and not `hour_reviews.new`: a new record on a loaded
    # association is autosaved by any later `update!` on the project, and this
    # one is built on every render of the review page, including the renders
    # that end in a rejection.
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

  # Joe has been told about it. Only ever moves an unchecked submission, so a
  # reship does not throw away an answer that has already come back.
  def integrity_check_sent!(fraud_id)
    attrs = { fraud_project_id: fraud_id.presence }.compact
    attrs[:integrity_status] = :pending if integrity_unchecked?
    return if attrs.empty?

    update_columns(**attrs, updated_at: Time.current)
  end

  # Waiting on Joe, or turned down by it. Either way nothing is paid.
  def integrity_blocking? = integrity_pending? || integrity_failed?

  def reward_released? = released_at.present?

  # Every coin this submission has put in the participant's ledger: shipping it,
  # the approval, and each devlog the approval paid for. A devlog entry names
  # the devlog as its source rather than the submission, so it is gathered
  # separately rather than being missed. `ship_history` splits these by ship.
  def ledger_entries
    LedgerEntry.where(source: self)
               .or(LedgerEntry.where(kind: :devlogged, source: devlogs))
               .order(:created_at)
  end

  # nil rather than 0 when the ledger has nothing to say about this submission.
  # A reader has to be able to tell "nothing has been paid yet" from "a payment
  # was made and it came to nothing", and one number cannot carry both.
  def paid_coins
    paid = ledger_entries.pluck(:coins)
    paid.sum if paid.any?
  end

  # The webhook's whole effect. `at` is Joe's timestamp rather than ours, so
  # the record says when the decision was made and not when it arrived.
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

  # Both halves have said yes and nothing has been paid yet. Called from the
  # verdict and from the webhook, because either can be the one that finishes
  # it. Returns false when there is nothing to release, so a caller can tell
  # whether this was the moment.
  #
  # `announce: false` for the caller that is already sending a DM about the
  # same act. One decision, one DM: an approval that pays immediately says so
  # in the verdict message rather than in a second one behind it.
  def release_reward!(announce: true)
    return false unless approved? && !integrity_blocking? && !reward_released?

    return grant_release!.present? unless announce

    entry = nil
    extra = Notices.standing_change(user) { entry = grant_release! }
    return false if entry.nil?

    Notices.released(self, coins: entry.coins, gems: gems_released, extra: extra)
    true
  end

  # --- Escalating it -----------------------------------------------------

  def flagged? = flagged_at.present?

  # Only an admin decides a flagged submission. Everything else a reviewer can
  # do to it, commenting and reading, is unchanged.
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

  # --- Devlogs -----------------------------------------------------------
  #
  # Optional from end to end. None of these hold a verdict up except
  # `devlogs_awaiting_review`, and that one only asks a reviewer to answer what
  # the participant already wrote.

  # An approved submission is the record of what was approved, and a devlog
  # added afterwards would be a note on a closed book.
  def devloggable? = !approved? && !deleted?

  # The round under review: everything written since the last verdict, which is
  # everything no reviewer has been asked about yet. Anchored on the verdict and
  # not on `shipped_at`, because a devlog written the day before a reship came
  # in first and is still work this round has to answer for.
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

  # Cached values only. Refreshing is Hackatime::Refresher's job, so rendering
  # never blocks on the network.
  #
  # `sum(&:...)` rather than `sum(:...)`: the symbol form issues its own SQL
  # SUM, which throws away `includes(:hackatime_links)` and costs the review
  # queue one query per row. The column is `null: false, default: 0`.
  def counted_seconds = hackatime_links.sum(&:counted_seconds)

  def counted_hours = hours(counted_seconds)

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

  def decide!(verdict, reviewer:, body:, justification: nil, hours: nil, high_quality: false)
    # One decision, one DM: whatever the verdict moved rides along with it.
    extra = Notices.standing_change(user) do
      record_decision(verdict, reviewer, body, justification, hours, high_quality)
    end
    # The entry the DM points at, so somebody arriving from Slack lands on the
    # reviewer's words in the history rather than at the top of the page.
    entry = events.shared.where(kind: verdict).last
    Notices.verdict(self, verdict: verdict, reason: body, extra: extra, anchor: entry&.anchor)
  end

  def record_decision(verdict, reviewer, body, justification, hours = nil, high_quality = false)
    transaction do
      # Checked against a locked row, not in the controller: the check and the
      # write have to be one step or two reviewers both pass it.
      lock!
      raise ActiveRecord::RecordInvalid, self unless decidable?

      # Reviewing happens after a round closes, so verdicts skip the lock.
      # `ship!` does not set this, so nobody can ship past the deadline.
      self.bypass_submission_lock = true
      update!(status: verdict, high_quality: verdict == :approved && !!high_quality)

      # The hours are part of the approval and not a separate act, so they are
      # written under the same lock. Nothing is recorded for a rejection: no
      # hours were approved, and the next round starts from the same place.
      # Written before the verdict entry rather than after it, because the
      # entry names the round it approved and an event cannot be edited once
      # it is saved.
      review = record_hours(hours, reviewer) if verdict == :approved && hours.present?

      events.create!(actor: reviewer, kind: verdict, body: body, visibility: :shared,
                     details: review ? { "hour_review_id" => review.id } : nil)
      # A second entry rather than a field on the first, so nothing has to
      # decide at render time which half of a row a reader may see.
      events.create!(actor: reviewer, kind: :justified, body: justification,
                     visibility: :internal) if justification.present?
    end

    # Outside the transaction and after it: an approval only pays once the
    # integrity check has passed too, and when it has not yet, the payment is
    # the webhook's to make later. The verdict DM is already on its way, so
    # this one does not send its own.
    release_reward!(announce: false) if verdict == :approved
  end

  # The hours half of an approval: the round is saved and an internal entry
  # records what it came to, so the number and the reasoning behind it are in
  # the same history as everything else a reviewer did.
  #
  # `hours` is the unsaved HourReview the form built.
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

  # The gems this submission has paid, which is one or none: the reviewer's
  # tick. Read back off the ledger rather than assumed from `high_quality?`,
  # so a re-release that paid nothing new says nothing new either.
  def gems_released
    LedgerEntry.where(user: user, kind: :high_quality, source: self).sum(:gems)
  end

  # The write half of a release. Nil when somebody else got there first.
  def grant_release!
    entry = transaction do
      # Checked again under the lock: the verdict and the webhook can arrive at
      # the same moment, and both of them call this.
      lock!
      next if reward_released?

      self.bypass_submission_lock = true
      update!(released_at: Time.current)
      # Every devlog a reviewer counted is paid here and not when they counted
      # it: a devlog is paid for work on a submission that got through, so the
      # submission getting through is the moment. Idempotent on the devlog, so
      # one that was already paid by a late approval is not paid twice.
      devlogs.approved.each(&:pay!)
      paid = LedgerEntry.grant!(user: user, kind: :approved, source: self)
      # The gem rides on the same release as the coins, so a submission that
      # never passes the integrity check never pays one either. Idempotent on
      # the submission the same way the approval is.
      LedgerEntry.grant!(user: user, kind: :high_quality, source: self) if high_quality?
      paid
    end

    export_hours! if entry
    entry
  end

  # The programme's own base hears about a submission when it has passed both
  # stages and not before: an approval still waiting on the integrity check is
  # not a submission anybody should be paying out on.
  def export_hours!
    review = last_hour_review
    return if review.nil? || review.exported?

    YswsExportJob.perform_later(review.id)
  end

  # No actor: Joe is not a person, and crediting the reviewer who happened to
  # be looking would put somebody else's name on a machine's decision.
  def flag_for_failed_integrity!
    return if flagged?

    body = [ "The integrity check did not pass.",
             ("Trust score #{integrity_trust_score}." if integrity_trust_score),
             integrity_reason.presence ].compact.join(" ")

    flag!(actor: nil, body: body)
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

  # On the record for the same reason as the lock below, and on create only:
  # somebody who aged out mid-round finishes and ships what they already had.
  def owner_must_not_have_aged_out
    return if user.nil? || user.can_start_projects?

    errors.add(:base, "You're over 18, so you can't start new projects. " \
                      "You can still finish and submit what you've started.")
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
