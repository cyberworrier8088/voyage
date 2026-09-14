# frozen_string_literal: true

class PublicProjectsController < ApplicationController
  include PublicProfiles

  throttle to: 120, within: 1.minute, with: -> { head :too_many_requests }

  def show
    project = own_project || public_project
    return unless project

    @project = project
    @owner = project.user == current_user
    @comments = project.project_comments.newest_first.includes(:author)
  end

  private

  # Your own approved project always renders, even with the profile opted out, same as your own profile page.
  def own_project
    return unless signed_in? && current_user.username.present?
    return unless Usernames.normalize(params[:username]) == current_user.username

    current_user.projects.approved.find_by(id: params[:id])
  end

  def public_project
    user = public_profile
    return unless user

    project = user.projects.approved.find_by(id: params[:id])
    raise ActionController::RoutingError, "Not Found" unless project

    project
  end

  def redirect_to_current_name(user)
    redirect_to public_project_path(user.username, params[:id]), status: :moved_permanently
  end
end
