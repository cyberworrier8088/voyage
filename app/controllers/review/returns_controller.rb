# frozen_string_literal: true

module Review
  class ReturnsController < BaseController
    def update
      review_return = ReviewReturn.open.joins(:project).find(params[:id])
      review = review_return.hour_review
      raise ActiveRecord::RecordNotFound unless admin? || review.reviewer_id == current_user.id

      submitted = params[:review_return]
      corrections = review_return.corrections_from(submitted.respond_to?(:to_unsafe_h) ? submitted : {})
      # Checked before resolve! so Airtable is never patched with text the model would then refuse to save.
      error = review_return.correction_error(corrections)
      return reject_form(error, review_project_path(review.project)) if error

      unified_note = HourReview::UNIFIED_NOTE if review.unified_submitted?
      if (changed = review_return.resolve!(corrections, by: current_user))
        updated = "Updated: #{changed.keys.map { ReviewReturn::LABELS.fetch(it) }.join(", ")}"
        Notification.record!(user: review_return.requested_by, actor: current_user, kind: :review,
                             subject: review.project, body: [ updated, unified_note ].compact.join(". "),
                             title: "#{current_user.display_name} answered the return on #{review.project.title}",
                             path: review_unified_review_path(review))
      end
      redirect_to review_project_path(review.project),
                  notice: [ "Saved. The changed fields were updated in Airtable and the return is closed.",
                            unified_note ].compact.join(" ")
    rescue Airtable::Client::Error
      reject_form("Airtable couldn't be updated, so the return is still open. Try saving again.",
                  review_project_path(review.project))
    end
  end
end
