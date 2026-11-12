# frozen_string_literal: true

module Review
  class ReturnsController < BaseController
    def update
      review_return = ReviewReturn.open.find(params[:id])
      review = review_return.hour_review
      raise ActiveRecord::RecordNotFound unless admin? || review.reviewer_id == current_user.id

      text = params[:corrected_justification].to_s.strip
      if text.blank?
        return redirect_to review_project_path(review.project),
                           alert: "Write the corrected justification first."
      end
      # Checked before resolve! so Airtable is never patched with text the model would then refuse to save.
      if text.length > 5_000
        return redirect_to review_project_path(review.project),
                           alert: "That justification is too long."
      end

      if review_return.resolve!(text, by: current_user)
        Notification.record!(user: review_return.requested_by, actor: current_user, kind: :review,
                             subject: review.project, body: text.truncate(140),
                             title: "#{current_user.display_name} rewrote the justification for #{review.project.title}",
                             path: review_unified_review_path(review))
      end
      redirect_to review_project_path(review.project),
                  notice: "Corrected justification saved and written to Airtable."
    rescue Airtable::Client::Error
      redirect_to review_project_path(review.project),
                  alert: "Airtable could not be updated, so the return stays open. Try again."
    end
  end
end
