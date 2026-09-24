# frozen_string_literal: true

module Admin
  class DashboardController < BaseController
    skip_before_action :require_admin!
    before_action :require_reviewer!

    def show
      return unless admin?

      @user_count = User.count
      @admin_count = User.admins.count
      @project_count = Project.count
      @connected_count = User.where.not(hackatime_access_token: nil).count
      @recent_projects = Project.newest_first.limit(6).includes(:user, screenshot_attachment: :blob)
      @counted_seconds = HackatimeLink.sum(:counted_seconds)
      if current_user.super_admin?
        @error_count = ErrorReport.open.count
        @errors = ErrorReport.open.newest_first.limit(5)
      end
    end
  end
end
