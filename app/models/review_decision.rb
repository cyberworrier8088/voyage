# frozen_string_literal: true

# A reviewer's verdict, as a thing that can be filled in wrongly.
#
# The rules about *what a verdict must say* live here rather than in the
# controller or in Project, because they are form rules: they have to come back
# to the reviewer attached to the field they belong to, with the half-written
# text still in the boxes. Project#approve! and #reject! are the mechanism and
# assume they have been given what they need.
#
# The one rule worth stating twice: nothing is ever rejected without a reason,
# and nothing is ever approved without an internal justification. Those are the
# two failures a review panel cannot be allowed to make easy.
class ReviewDecision
  include ActiveModel::Model
  include Hours

  VERDICTS = %w[approve reject].freeze

  attr_accessor :project, :reviewer, :verdict, :message, :justification
  # The hours half of the form. `approved_hours` is what is in the box,
  # `ai_reduced` the state of the toggle, and `hours_justification` the one
  # line that has to be there when either of them moved the number.
  attr_accessor :approved_hours, :hours_justification
  attr_writer :ai_reduced, :high_quality

  validates :verdict, inclusion: { in: VERDICTS, message: "must be approve or reject" }

  validates :message, presence: {
    message: "is what the participant will read, so it cannot be blank"
  }
  validates :message, :justification, length: { maximum: 5_000 }

  # Only on approval. A rejection's reason is already the whole story, and
  # asking for it twice teaches reviewers to paste the same paragraph into both
  # boxes, which makes both worthless.
  validates :justification, presence: {
    message: "is the internal case for approving, and is required"
  }, if: :approving?

  validate :hours_must_be_within_the_window, if: :approving?
  validate :moved_hours_must_be_justified, if: :approving?

  validate :project_must_be_open
  validate :devlogs_must_be_answered
  validate :flagged_is_an_admins_to_decide
  validate :reviewer_must_be_a_reviewer
  validate :reviewer_must_not_own_it

  def approving? = verdict == "approve"

  # The gem box. Off unless it was ticked, and meaningless on a rejection: a
  # submission being sent back is not also being called good work.
  def high_quality? = approving? && ActiveModel::Type::Boolean.new.cast(@high_quality)

  # On unless it was explicitly switched off, so a form that never rendered the
  # toggle still gets the reduction.
  def ai_reduced? = @ai_reduced.nil? || ActiveModel::Type::Boolean.new.cast(@ai_reduced)

  # The ship this decision would write. Built once and reused, so the numbers
  # the validations read are the numbers that get saved.
  def hour_review
    @hour_review ||= project.next_hour_review(reviewer: reviewer, ai_reduced: ai_reduced?).tap do |review|
      review.approved_seconds = typed_seconds(review) || review.computed_seconds
      review.justification = hours_justification.presence
    end
  end

  # What the platform would have approved with nothing touched: the reduction
  # on, and the box left as it was pre-filled. Anything else is an adjustment.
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
                       hours: hour_review, high_quality: high_quality?)
    else
      project.reject!(reviewer: reviewer, reason: message)
    end

    true
  rescue ActiveRecord::RecordInvalid => e
    # Usually a lost race: someone else decided this between the page rendering
    # and the form arriving, which Project#decide! checks under a lock. Not
    # always, though. The round it writes has rules of its own, so the record
    # is asked before the race is blamed.
    errors.add(:base, if project.reload.decidable?
      e.record.errors.full_messages.to_sentence.presence || "That could not be saved."
    else
      "This submission has already been decided."
    end)
    false
  end

  private

  # Nil when the box was left alone, so the pre-filled figure stands.
  #
  # The box works in tenths of an hour, so what it shows is a rounded version
  # of the seconds behind it and typing that figure back means the seconds it
  # came from. Without this, approving the pre-filled number either overshoots
  # the window or reads as an adjustment nobody made.
  def typed_seconds(review)
    return nil if approved_hours.blank?

    seconds = (approved_hours.to_f * 3600).round
    return review.computed_seconds if same_tenth?(seconds, review.computed_seconds)
    return review.window_seconds if same_tenth?(seconds, review.window_seconds)

    seconds
  end

  def same_tenth?(one, other) = hours(one) == hours(other)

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

  # Every way the number can move, whether the box, the toggle or both, asks
  # for the same one line, because the log has to say why in every case.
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

  # Every devlog written since the ship under review gets an answer before the
  # submission does. They are optional to write and not optional to read: an
  # approved submission pays its devlogs out, so a verdict recorded over a
  # pending one is a payment nobody decided.
  def devlogs_must_be_answered
    return if project.blank?

    waiting = project.devlogs_awaiting_review.count
    return if waiting.zero?

    errors.add(:base, "#{waiting} #{'devlog'.pluralize(waiting)} written since the last ship " \
                      "#{waiting == 1 ? 'is' : 'are'} still waiting on an answer. Count them or " \
                      "send them back first.")
  end

  # A flag is a request for a second pair of eyes, and it is not answered by
  # the next reviewer down the list pressing approve anyway.
  def flagged_is_an_admins_to_decide
    return unless project&.flagged?
    return if reviewer&.admin?

    errors.add(:base, "This submission has been flagged for an admin, so only an admin can decide it.")
  end

  def reviewer_must_be_a_reviewer
    return if reviewer&.can_review?

    errors.add(:base, "You are not a reviewer.")
  end

  # Reviewing your own work is not review. Reviewers and admins are both held to
  # it; a super admin is not, because somebody has to be able to finish a
  # submission nobody else can reach. See User#can_review_own_work?.
  def reviewer_must_not_own_it
    return unless project && reviewer
    return unless project.user_id == reviewer.id
    return if reviewer.can_review_own_work?

    errors.add(:base, "You cannot review your own submission.")
  end
end
