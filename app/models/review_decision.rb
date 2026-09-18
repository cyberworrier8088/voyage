# frozen_string_literal: true

class ReviewDecision
  include ActiveModel::Model
  include Hours

  VERDICTS = %w[approve reject].freeze

  HARDWARE_CHECKS = {
    "readme_render" => { label: "The README includes a render of the hardware", unless: nil },
    "bill_of_materials" => { label: "There is an itemised bill of materials, with a cost and a " \
                                    "description for every item", unless: nil },
    "render_picture" => { label: "There is a picture of the render", unless: nil },
    "schematic_picture" => { label: "There is a picture of the schematic",
                             unless: "not a PCB project" },
    "pcb_files" => { label: "All the PCB files needed to make it are included",
                     unless: "not a PCB project" },
    "firmware" => { label: "The firmware files are included",
                    unless: "needs no firmware to be used" },
    "cad_files" => { label: "The CAD files are in a modifiable format, such as STEP",
                     unless: "has no CAD parts" }
  }.freeze

  attr_accessor :project, :reviewer, :verdict, :message, :justification
  attr_accessor :approved_hours, :hours_justification, :alternate_tracking
  attr_writer :ai_reduced, :high_quality
  attr_writer :hardware_checks, :hardware_not_applicable, :hardware_override

  validates :verdict, inclusion: { in: VERDICTS, message: "must be approve or reject" }

  validates :message, presence: {
    message: "is what the participant will read, so it cannot be blank"
  }
  validates :message, :justification, length: { maximum: 5_000 }

  validates :justification, presence: {
    message: "is the internal case for approving, and is required"
  }, if: :approving?

  validate :hours_must_be_within_the_window, if: :approving?
  validate :moved_hours_must_be_justified, if: :approving?
  validates :alternate_tracking, length: { maximum: 5_000 }
  # The unified export has a column for it, and the reviewer is the one person who can answer.
  validates :alternate_tracking, presence: {
    message: "is needed: no Hackatime project is linked, so say how the hours were tracked"
  }, if: -> { approving? && project&.hackatime_links&.none? }
  validate :hardware_must_be_confirmed, if: :hardware_gated?

  validate :project_must_be_open
  validate :devlogs_must_be_answered
  validate :flagged_is_an_admins_to_decide
  validate :reviewer_must_be_a_reviewer
  validate :reviewer_must_not_own_it

  def approving? = verdict == "approve"

  def high_quality? = approving? && ActiveModel::Type::Boolean.new.cast(@high_quality)

  def ai_reduced? = @ai_reduced.nil? || ActiveModel::Type::Boolean.new.cast(@ai_reduced)

  def hardware_gated? = approving? && !!project&.hardware?

  def hardware_checked?(key) = boolean(@hardware_checks.to_h[key.to_s])

  def hardware_not_applicable?(key) = boolean(@hardware_not_applicable.to_h[key.to_s])

  # The box is only rendered for admins, but the param is checked against the reviewer rather than trusted to match.
  def hardware_overridden? = boolean(@hardware_override) && !!reviewer&.admin?

  def hardware_missing
    HARDWARE_CHECKS.reject do |key, check|
      hardware_checked?(key) || (check[:unless] && hardware_not_applicable?(key))
    end.keys
  end

  def hardware_details
    return {} unless hardware_gated?

    checks = HARDWARE_CHECKS.keys.index_with do |key|
      if hardware_checked?(key) then "confirmed"
      elsif HARDWARE_CHECKS[key][:unless] && hardware_not_applicable?(key) then "not_applicable"
      else "unconfirmed"
      end
    end
    { "hardware_checks" => checks, "hardware_override" => hardware_overridden? }
  end

  def hour_review
    @hour_review ||= project.next_hour_review(reviewer: reviewer, ai_reduced: ai_reduced?).tap do |review|
      review.approved_seconds = typed_seconds(review) || review.computed_seconds
      review.justification = hours_justification.presence
      review.alternate_tracking = alternate_tracking.presence
    end
  end

  def default_seconds
    @default_seconds ||= HourReview.compute(
      window_seconds: hour_review.window_seconds,
      window_ai_seconds: hour_review.window_ai_seconds
    )
  end

  def save
    return false unless valid?

    if approving?
      project.approve!(reviewer: reviewer, message: message, justification: justification,
                       hours: hour_review, high_quality: high_quality?, details: hardware_details)
    else
      project.reject!(reviewer: reviewer, reason: message)
    end

    true
  rescue ActiveRecord::RecordInvalid => e
    # Usually a lost race (Project#decide! checks under a lock), but check rather than assume.
    errors.add(:base, if project.reload.decidable?
      e.record.errors.full_messages.to_sentence.presence || "That could not be saved."
    else
      "This submission has already been decided."
    end)
    false
  end

  private

  # The box shows hours rounded to a tenth, so typing that figure back is snapped to the real seconds value it rounds from, rather than taken literally.
  def typed_seconds(review)
    return nil if approved_hours.blank?

    seconds = (approved_hours.to_f * 3600).round
    return review.computed_seconds if same_tenth?(seconds, review.computed_seconds)
    return review.window_seconds if same_tenth?(seconds, review.window_seconds)

    seconds
  end

  def same_tenth?(one, other) = hours(one) == hours(other)

  def boolean(value) = ActiveModel::Type::Boolean.new.cast(value) || false

  def hardware_must_be_confirmed
    return if hardware_overridden?

    left = hardware_missing.size
    return if left.zero?

    errors.add(:hardware_checks, "must all be confirmed (or marked as not applying) before a " \
                                 "hardware submission is approved: #{left} " \
                                 "#{'check'.pluralize(left)} left")
  end

  def hours_must_be_within_the_window
    return if project.blank?
    return if approved_hours.blank?

    if approved_hours.to_s !~ /\A\d+(\.\d+)?\z/
      errors.add(:approved_hours, "has to be a number of hours")
    elsif hour_review.approved_seconds > hour_review.window_seconds
      errors.add(:approved_hours,
                 "is more than the #{hour_review.window_hours}h tracked since the last ship")
    end
  end

  def moved_hours_must_be_justified
    return if project.blank?
    return if hour_review.approved_seconds == default_seconds
    return if hours_justification.present?

    errors.add(:hours_justification, "is needed when the approved hours are changed")
  end

  def project_must_be_open
    return if project&.decidable?

    errors.add(:base, "Only a submission waiting for review can be decided.")
  end

  # Approving the submission pays out its devlogs, so a pending one left unanswered would get paid without anyone deciding to.
  def devlogs_must_be_answered
    return if project.blank?

    waiting = project.devlogs_awaiting_review.count
    return if waiting.zero?

    errors.add(:base, "#{waiting} #{'devlog'.pluralize(waiting)} written since the last ship " \
                      "#{waiting == 1 ? 'is' : 'are'} still waiting on an answer. Count them or " \
                      "reject them first.")
  end

  def flagged_is_an_admins_to_decide
    return unless project&.flagged?
    return if reviewer&.admin?

    errors.add(:base, "This submission has been flagged for an admin, so only an admin can decide it.")
  end

  def reviewer_must_be_a_reviewer
    return if reviewer&.can_review?

    errors.add(:base, "You are not a reviewer.")
  end

  # Super admins are exempt from the self-review ban so somebody can always finish a submission nobody else can reach.
  def reviewer_must_not_own_it
    return unless project && reviewer
    return unless project.user_id == reviewer.id
    return if reviewer.can_review_own_work?

    errors.add(:base, "You cannot review your own submission.")
  end
end
