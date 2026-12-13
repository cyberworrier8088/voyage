# frozen_string_literal: true

module Review
  # Admin-only: approving releases the payout.
  class DeductionsController < BaseController
    before_action :require_admin!

    def create
      project = review_project
      if project.user_id == current_user.id
        return redirect_to review_project_path(project), alert: "You can't approve a deduction on your own project."
      end

      hours = Float(params.dig(:deduction, :hours).to_s, exception: false)
      return redirect_to review_project_path(project), alert: "Enter the approved hours." if hours.nil? || hours.negative?

      error = project.approve_deduction!(actor: current_user, seconds: (hours * 3600).round)
      if error
        redirect_to review_project_path(project), alert: error
      else
        redirect_to review_project_path(project), notice: "Deduction approved. Payout released."
      end
    end
  end
end
