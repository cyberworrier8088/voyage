# frozen_string_literal: true

class ProfileProjectsController < ApplicationController
  include PublicProfiles

  throttle to: 120, within: 1.minute, with: -> { head :too_many_requests }

  def show
    user = own_profile || public_profile
    return unless user

    profile_sidebar(user)
    @projects = paginate(profile_projects(user), per: 24)
  end

  private

  def redirect_to_current_name(user)
    redirect_to profile_projects_path(user.username), status: :moved_permanently
  end
end
