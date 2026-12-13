# frozen_string_literal: true

module Review
  class ClaimsController < BaseController
    def create
      project = review_project
      if project.take_over_claim!(current_user, from: params[:from])
        previous = User.find(params[:from])
        redirect_to review_project_path(project, review_queue_params), notice: "Taken over from #{previous.display_name}."
      else
        redirect_to review_project_path(project, review_queue_params), alert: "Couldn't take it over. The claim changed."
      end
    end

    def destroy
      review_project.release_claim!(current_user)
      redirect_to review_root_path(review_queue_params), notice: "Released."
    end
  end
end
