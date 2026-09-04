# frozen_string_literal: true

module Review
  # The reviewer (or an admin stepping in) resolving a returned review with a
  # corrected justification. The Airtable patch happens inside resolve!; if it
  # fails the return stays open.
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
      # Checked before resolve! so Airtable is never patched with text the
      # model would then refuse to save.
      if text.length > 5_000
        return redirect_to review_project_path(review.project),
                           alert: "That justification is too long."
      end

      review_return.resolve!(text, by: current_user)
      redirect_to review_project_path(review.project),
                  notice: "Corrected justification saved and written to Airtable."
    rescue Airtable::Client::Error
      redirect_to review_project_path(review.project),
                  alert: "Airtable could not be updated, so the return stays open. Try again."
    end
  end
end
