# frozen_string_literal: true

module Review
  # Approving releases the payout, so Project#approve_deduction! checks who may do it.
  class DeductionsController < BaseController
    def create
      project = review_project
      hours = Float(params.dig(:deduction, :hours).to_s, exception: false)
      return redirect_to review_project_path(project), alert: "Enter the approved hours." if hours.nil? || hours.negative?

      error = project.approve_deduction!(actor: current_user, seconds: (hours * 3600).round)
      if error
        redirect_to review_project_path(project), alert: error
      else
        note = " #{HourReview::UNIFIED_NOTE}" if project.deduction_round&.unified_submitted?
        redirect_to review_project_path(project), notice: "Deduction approved. Payout released.#{note}"
      end
    end
  end
end
