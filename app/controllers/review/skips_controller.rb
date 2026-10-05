# frozen_string_literal: true

module Review
  class SkipsController < BaseController
    def create
      project = review_project
      ReviewSkip.skip!(user: current_user, project: project)
      project.release_claim!(current_user)

      upcoming = Project.awaiting_review.where.not(user: current_user)
                        .claimable_by(current_user).not_skipped_by(current_user).first
      if upcoming
        redirect_to review_project_path(upcoming)
      else
        redirect_to review_root_path, notice: "Nothing else is waiting."
      end
    end
  end
end
