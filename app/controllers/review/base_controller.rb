# frozen_string_literal: true

module Review
  class BaseController < ApplicationController
    before_action :require_reviewer!
    layout "admin"

    private

    def review_project = Project.not_draft.find(params[:project_id])
  end
end
