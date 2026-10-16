# frozen_string_literal: true

module Review
  class BaseController < ApplicationController
    before_action :require_reviewer!
    layout "admin"

    QUEUE_PARAMS = %i[list q type platform ship sort group page].freeze

    helper_method :review_queue_params

    private

    def review_project = Project.not_draft.find(params[:project_id])

    # The queue view a reviewer came from, carried through project links and back again.
    def review_queue_params = params.permit(*QUEUE_PARAMS).to_h.compact_blank

    def next_in_queue
      Project.awaiting_review.where.not(user: current_user)
             .claimable_by(current_user).not_skipped_by(current_user).first
    end
  end
end
