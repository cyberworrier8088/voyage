# frozen_string_literal: true

module Review
  # Reviewers, admins and super admins all land here and see the same panel;
  # role/edit differences don't apply within this namespace.
  class BaseController < ApplicationController
    before_action :require_reviewer!
    layout "admin"

    private

    def review_project = Project.not_draft.find(params[:project_id])
  end
end
