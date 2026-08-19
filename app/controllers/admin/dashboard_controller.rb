# frozen_string_literal: true

module Admin
  class DashboardController < BaseController
    def show
      @user_count = User.count
      @admin_count = User.admins.count
      @project_count = Project.count
      @connected_count = User.where.not(hackatime_access_token: nil).count
      @recent_projects = Project.newest_first.limit(6).includes(:user, screenshot_attachment: :blob)
      @counted_seconds = HackatimeLink.sum(:counted_seconds)
      # The top of the pile, not all of it: the panel is a pointer at the page
      # that has the rest.
      @errors = ErrorReport.open.newest_first.limit(5)
      @error_count = ErrorReport.open.count
    end
  end
end
