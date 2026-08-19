# frozen_string_literal: true

# A reviewer's verdict, as a thing that can be filled in wrongly.
#
# The rules about *what a verdict must say* live here rather than in the
# controller or in Project, because they are form rules: they have to come back
# to the reviewer attached to the field they belong to, with the half-written
# text still in the boxes. Project#approve! and #reject! are the mechanism and
# assume they have been given what they need.
#
# The one rule worth stating twice: nothing is ever sent back without a reason,
# and nothing is ever approved without an internal justification. Those are the
# two failures a review panel cannot be allowed to make easy.
class ReviewDecision
  include ActiveModel::Model

  VERDICTS = %w[approve reject].freeze

  attr_accessor :project, :reviewer, :verdict, :message, :justification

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

  validate :project_must_be_open
  validate :flagged_is_an_admins_to_decide
  validate :reviewer_must_be_a_reviewer
  validate :reviewer_must_not_own_it

  def approving? = verdict == "approve"

  def save
    return false unless valid?

    if approving?
      project.approve!(reviewer: reviewer, message: message, justification: justification)
    else
      project.reject!(reviewer: reviewer, reason: message)
    end

    true
  rescue ActiveRecord::RecordInvalid
    # Lost a race: someone else decided this between the page rendering and the
    # form arriving. Project#decide! checks that under a lock, and this is what
    # it looks like from up here.
    errors.add(:base, "This submission has already been decided.")
    false
  end

  private

  def project_must_be_open
    return if project&.decidable?

    errors.add(:base, "Only a submission waiting for review can be decided.")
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

  # Reviewing your own work is not review. Admins are not exempt: the point is
  # the record, and a self-approval in the trail is worth nothing to whoever
  # reads it later.
  def reviewer_must_not_own_it
    return unless project && reviewer
    return unless project.user_id == reviewer.id

    errors.add(:base, "You cannot review your own submission.")
  end
end
