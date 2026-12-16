# frozen_string_literal: true

module Review
  class ReturnsController < BaseController
    def update
      review_return = ReviewReturn.open.joins(:project).find(params[:id])
      review = review_return.hour_review
      raise ActiveRecord::RecordNotFound unless admin? || review.reviewer_id == current_user.id

      text = params[:corrected_justification].to_s.strip
      return reject_form("Write the corrected justification first.", review_project_path(review.project)) if text.blank?
      # Checked before resolve! so Airtable is never patched with text the model would then refuse to save.
      return reject_form("That justification is too long.", review_project_path(review.project)) if text.length > 5_000

      if review_return.resolve!(text, by: current_user)
        Notification.record!(user: review_return.requested_by, actor: current_user, kind: :review,
                             subject: review.project, body: text.truncate(140),
                             title: "#{current_user.display_name} rewrote the justification for #{review.project.title}",
                             path: review_unified_review_path(review))
      end
      redirect_to review_project_path(review.project),
                  notice: "Corrected justification saved and written to Airtable."
    rescue Airtable::Client::Error
      reject_form("Airtable couldn't be updated, so the return stays open. Try again.",
                  review_project_path(review.project))
    end
  end
end
