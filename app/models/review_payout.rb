# frozen_string_literal: true

# What one review decision earns its reviewer, priced when the decision is made. An approval stays held
# until its reward is released (so the fraud check, and any hours deduction, are settled first).
class ReviewPayout < ApplicationRecord
  BASE_CENTS = 40
  DEVLOG_CENTS = 5
  HOUR_CENTS = 10
  FREE_HOURS = 20
  CAP_CENTS = 200
  class_attribute :spot_check_rate, default: 0.1

  belongs_to :reviewer, class_name: "User"
  belongs_to :project, -> { including_deleted }
  belongs_to :project_event
  belongs_to :ship_snapshot, optional: true
  belongs_to :hour_review, optional: true
  belongs_to :spot_checked_by, class_name: "User", optional: true
  belongs_to :paid_by, class_name: "User", optional: true

  enum :verdict, { approved: 0, rejected: 1 }, validate: true
  enum :spot_check, { not_selected: 0, pending: 1, passed: 2, failed: 3 }, prefix: true, validate: true

  scope :newest_first, -> { order(created_at: :desc, id: :desc) }
  scope :unpaid, -> { where(paid_at: nil) }
  scope :live, -> { where(voided_at: nil).where.not(spot_check: :failed) }
  scope :payable, -> { live.unpaid.where.not(released_at: nil).where.not(spot_check: :pending) }
  scope :held, -> { live.unpaid.where(released_at: nil).or(live.unpaid.spot_check_pending) }

  def self.parts_for(devlogs:, seconds:, base_only: false)
    return { base: BASE_CENTS, devlogs: 0, hours: 0 } if base_only

    over = [ seconds / 3600.0 - FREE_HOURS, 0 ].max
    { base: BASE_CENTS, devlogs: devlogs * DEVLOG_CENTS, hours: (over * HOUR_CENTS).floor }
  end

  def self.cents_for(...) = [ parts_for(...).values.sum, CAP_CENTS ].min

  def parts = self.class.parts_for(devlogs: devlog_count, seconds: seconds, base_only: base_only)

  def self.owed_cents(reviewer) = payable.where(reviewer: reviewer).sum(:cents)

  # Idempotent on the decision, so the live hook and the backfill can both run over it.
  def self.record!(event, released_at: nil, spot_check: nil)
    return unless event.approved? || event.rejected?
    return if event.actor_id.nil? || event.actor_id == event.project.user_id

    find_by(project_event: event) || transaction(requires_new: true) do
      create!(**inputs(event), project_event: event, reviewer_id: event.actor_id, project: event.project,
              verdict: event.kind, released_at: released_at || (event.created_at if event.rejected?),
              spot_check: spot_check || (rand < spot_check_rate ? :pending : :not_selected))
    end
  rescue ActiveRecord::RecordNotUnique
    find_by!(project_event: event)
  end

  # Prices only what was added since the ship before: a reship after a rejection shares its
  # Hackatime window with the rejected ship, so that ship's hours are taken off.
  def self.inputs(event)
    project = event.project
    snapshots = project.ship_snapshots.where(created_at: ..event.created_at).order(:created_at, :id).last(2)
    snapshot = snapshots.last
    previous = snapshots.size == 2 ? snapshots.first : nil
    review = event.approved? ? project.hour_reviews.find_by(id: event.details&.dig("hour_review_id")) : nil

    if snapshot
      seconds = snapshot.tracked_seconds
      seconds -= previous.tracked_seconds if previous&.rejected? && previous.window_start_at == snapshot.window_start_at
      from, to = previous&.created_at, snapshot.created_at
    else
      seconds = review&.tracked_seconds.to_i
      from = project.events.where(kind: %i[approved rejected]).where(created_at: ...event.created_at).maximum(:created_at)
      to = event.created_at
    end

    seconds = [ seconds, 0 ].max
    devlogs = project.devlogs.where(created_at: (from || Time.zone.at(0))...to).count
    base_only = event.rejected? && project.integrity_failed?
    { ship_snapshot: snapshot, hour_review: review, devlog_count: devlogs, seconds: seconds, base_only: base_only,
      cents: cents_for(devlogs: devlogs, seconds: seconds, base_only: base_only) }
  end

  def self.release_for!(project)
    approved.live.where(project: project, released_at: nil).update_all(released_at: Time.current, updated_at: Time.current)
  end

  # Takes the hours an approved fraud deduction cut off the round off the reviewer's priced hours too.
  # Priced from the decision again, so a later deduction replaces an earlier one instead of stacking.
  def self.deduct_for!(project, hour_review:, cut_seconds:)
    approved.unpaid.where(project: project, hour_review: hour_review, voided_at: nil).find_each do |payout|
      seconds = [ inputs(payout.project_event)[:seconds] - cut_seconds, 0 ].max
      payout.update!(seconds: seconds,
                     cents: cents_for(devlogs: payout.devlog_count, seconds: seconds, base_only: payout.base_only))
    end
  end

  def self.void_for!(project, reason:, hour_review: nil, ship_snapshot: nil)
    scope = approved.unpaid.where(project: project, voided_at: nil)
    if hour_review then scope = scope.where(hour_review: hour_review)
    elsif ship_snapshot then scope = scope.where(ship_snapshot: ship_snapshot)
    end
    scope.update_all(voided_at: Time.current, void_reason: reason, updated_at: Time.current)
  end

  # Prices every past decision the way the live hook would have. Approvals of a project whose
  # reward is still held stay held; the rest count as already released.
  def self.backfill!
    ProjectEvent.where(kind: %i[approved rejected]).where.not(actor_id: nil)
                .includes(:project).find_each do |event|
      next if exists?(project_event: event)

      project = event.project
      latest = project.events.where(kind: %i[approved rejected]).order(:created_at, :id).last == event
      held = event.approved? && latest && project.awaiting_release?
      payout = record!(event, released_at: held ? nil : event.created_at)
      next unless payout&.approved?

      if payout.hour_review&.reverted_at || payout.ship_snapshot&.reverted?
        payout.update!(voided_at: Time.current, void_reason: "The approval was reverted.")
      elsif project.integrity_failed?
        payout.update!(voided_at: Time.current, void_reason: "The fraud check failed.")
      end
    end
  end

  def state
    if voided_at || spot_check_failed? then :void
    elsif paid_at then :paid
    elsif released_at.nil? || spot_check_pending? then :held
    else :payable
    end
  end

  def held_reason
    return "Waiting on the fraud check" if released_at.nil?

    "Waiting on a spot-check" if spot_check_pending?
  end

  def void_explanation = spot_check_failed? ? "Failed the spot-check" : void_reason

  def hours = (seconds / 3600.0).round(1)

  def spot_check!(result, by:)
    update!(spot_check: result, spot_checked_by: by, spot_checked_at: Time.current)
  end

  # Only rows the admin was shown and that are still payable under the lock, so nothing created or held since is swept in.
  def self.pay!(reviewer:, ids:, by:)
    transaction do
      rows = payable.where(reviewer: reviewer, id: ids).lock.to_a
      next [] if rows.empty?

      where(id: rows.map(&:id)).update_all(paid_at: Time.current, paid_by_id: by.id, updated_at: Time.current)
      AdminAction.record(actor: by, target: reviewer, action: "reviewer_payouts.paid",
                         changes: { "ids" => rows.map(&:id), "cents" => rows.sum(&:cents) })
      rows
    end
  end
end
