# frozen_string_literal: true

module Review
  # Every review controller inherits from here, so the gate is one class-level
  # before_action on a shared parent rather than something each new action has
  # to remember to ask for.
  #
  # Reviewers, admins and super admins all land here and see the same panel.
  # The differences between them are about who may hand out roles and who may
  # edit a submission's contents, neither of which happens in this namespace.
  class BaseController < ApplicationController
    before_action :require_reviewer!
    layout "admin"

    private

    # One scoped lookup for every review endpoint: never a draft, never
    # somebody else's by accident of a missing scope. Actions that need it
    # assign `@project = review_project` themselves.
    def review_project = Project.not_draft.find(params[:project_id])
  end
end
