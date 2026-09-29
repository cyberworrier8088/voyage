# frozen_string_literal: true

module Review
  class CheckOverridesController < BaseController
    def create
      project = Project.find(params[:project_id])
      if project.user == current_user && !current_user.can_review_own_work?
        return redirect_to review_project_checks_path(project), alert: "You can't override checks on your own project."
      end

      run = project.check_runs.newest_first.first
      reason = params[:reason].to_s.strip
      return redirect_to review_project_checks_path(project), alert: "Give a reason for the override." if reason.blank?
      return redirect_to review_project_checks_path(project), alert: "Those checks aren't failing." if run.nil?

      run.override!(keys: params[:keys], by: current_user, reason: reason.truncate(1_000))
      redirect_to review_project_checks_path(project), notice: "Overridden. The owner can ship past these now."
    rescue ArgumentError
      redirect_to review_project_checks_path(project), alert: "Pick at least one failing check to override."
    end
  end
end
