# frozen_string_literal: true

class DevlogLinksController < ApplicationController
  skip_before_action :require_authentication!
  throttle_reads

  def show
    devlog = Devlog.includes(project: :user).find_by(id: params[:id])
    project = devlog&.project
    raise ActionController::RoutingError, "Not Found" unless project&.publicly_viewable?

    newer = project.devlogs.unscope(:order)
                   .where("(devlogs.created_at, devlogs.id) > (?, ?)", devlog.created_at, devlog.id).count
    page = newer / ProjectsController::DEVLOGS_PER + 1
    own = signed_in? && current_user.onboarded? && project.user_id == current_user.id

    redirect_to project_path(project, view: ("public" if own), page: (page if page > 1),
                                      anchor: helpers.dom_id(devlog))
  end
end
