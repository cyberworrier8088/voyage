# frozen_string_literal: true

# At most one open return per round (partial unique index); resolving patches the Airtable row with the corrected reasoning.
class ReviewReturn < ApplicationRecord
  belongs_to :hour_review
  belongs_to :requested_by, class_name: "User"

  has_one :project, through: :hour_review

  validates :reason, presence: true, length: { maximum: 2_000 }
  CORRECTION_PREFIX = "Corrected after a return:"

  validates :corrected_justification, length: { maximum: 5_000 }, allow_blank: true

  scope :open, -> { where(resolved_at: nil) }
  scope :newest_first, -> { order(created_at: :desc) }

  def resolved? = resolved_at.present?

  def reviewer = hour_review.reviewer

  # Patches Airtable first: if the patch fails, the return stays open and the caller retries.
  def resolve!(text, by:)
    raise ArgumentError, "a corrected justification is needed" if text.blank?
    return false if resolved?

    Airtable::YswsRecord.patch_justification!(hour_review, reasoning: text)

    transaction do
      update!(corrected_justification: text, resolved_at: Time.current)
      # Skips HourReview validations: the round is already approved and exported.
      hour_review.update_column(:technical_features, text)
      hour_review.project.events.create!(
        actor: by, kind: :justified, visibility: :internal,
        body: "#{CORRECTION_PREFIX} #{text}"
      )
    end
    true
  end
end
