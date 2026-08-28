# frozen_string_literal: true

module Admin
  # The one page reviewers can open in this namespace (it's the way into the
  # review queue). Admin-only sections gate on admin? within the view/action.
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
      # Count is visible to any admin; the messages themselves are super-admin only.
      @error_count = ErrorReport.open.count
      @errors = current_user.super_admin? ? ErrorReport.open.newest_first.limit(5) : []
    end
  end
end
