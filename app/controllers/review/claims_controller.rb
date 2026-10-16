# frozen_string_literal: true

module Review
  class ClaimsController < BaseController
    def destroy
      review_project.release_claim!(current_user)
      redirect_to review_root_path(review_queue_params), notice: "Released."
    end
  end
end
