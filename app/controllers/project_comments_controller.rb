# frozen_string_literal: true

class ProjectCommentsController < ApplicationController
  throttle to: 10, within: 1.minute, only: :create, with: -> { head :too_many_requests }

  before_action :set_project, only: :create

  def create
    comment = @project.project_comments.new(author: current_user, body: params[:body])

    unless comment.save
      return redirect_to public_project_path(params[:username], @project),
                         alert: comment.errors.full_messages.to_sentence
    end

    Notification.record!(
      user: @project.user, actor: current_user, kind: :comment, subject: comment,
      title: "#{current_user.display_name} commented on #{@project.title}",
      body: comment.body.truncate(140),
      path: public_project_path(params[:username], @project, anchor: helpers.dom_id(comment))
    )
    redirect_to public_project_path(params[:username], @project, anchor: "comments")
  end

  def destroy
    comment = ProjectComment.find(params[:id])
    # 404 rather than 403: whether a note exists isn't worth confirming to somebody removing it without cause.
    raise ActionController::RoutingError, "Not Found" unless comment.removable_by?(current_user)

    project = comment.project
    comment.destroy!
    redirect_to public_project_path(project.user.username, project, anchor: "comments")
  end

  private

  def set_project
    owner = User.find_by(username: Usernames.normalize(params[:username]))
    @project = owner && owner.projects.approved.find_by(id: params[:project_id])
    raise ActionController::RoutingError, "Not Found" unless @project&.publicly_viewable?
  end
end
