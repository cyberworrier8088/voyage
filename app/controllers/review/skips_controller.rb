# frozen_string_literal: true

module Review
  class SkipsController < BaseController
    def create
      project = review_project
      ReviewSkip.skip!(user: current_user, project: project)
      project.release_claim!(current_user)

      upcoming = next_in_queue
      if upcoming
        redirect_to review_project_path(upcoming, review_queue_params)
      else
        redirect_to review_root_path(review_queue_params), notice: "Nothing else is waiting."
      end
    end
  end
end
