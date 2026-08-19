# frozen_string_literal: true

module Admin
  # The one page in this namespace a reviewer can open: it is the way into the
  # review queue, so it cannot be admin-only. Everything on it that is an
  # admin's is drawn only for an admin.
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
      # The top of the pile, not all of it: the panel is a pointer at the page
      # that has the rest.
      @errors = ErrorReport.open.newest_first.limit(5)
      @error_count = ErrorReport.open.count
    end
  end
end
