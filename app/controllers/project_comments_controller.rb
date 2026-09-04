# frozen_string_literal: true

# Project pages are public to read, but commenting requires sign-in.
class ProjectCommentsController < ApplicationController
  throttle to: 10, within: 1.minute, only: :create, with: -> { head :too_many_requests }

  before_action :set_project, only: :create

  def create
    comment = @project.project_comments.new(author: current_user, body: params[:body])

    unless comment.save
      return redirect_to public_project_path(params[:username], @project),
                         alert: comment.errors.full_messages.to_sentence
    end

    redirect_to public_project_path(params[:username], @project, anchor: "comments")
  end

  def destroy
    comment = ProjectComment.find(params[:id])
    # 404 rather than 403: whether a note exists is not worth confirming to
    # somebody who has no business removing it.
    raise ActionController::RoutingError, "Not Found" unless comment.removable_by?(current_user)

    project = comment.project
    comment.destroy!
    redirect_to public_project_path(project.user.username, project, anchor: "comments")
  end

  private

  # 404, not 403: don't leak which projects exist behind hidden profiles.
  def set_project
    owner = User.find_by(username: Usernames.normalize(params[:username]))
    @project = owner && owner.projects.approved.find_by(id: params[:project_id])
    raise ActionController::RoutingError, "Not Found" unless @project&.publicly_viewable?
  end
end
