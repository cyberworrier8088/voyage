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
      @recent_projects = Project.newest_first.limit(6).includes(:user, screenshot_attachment: AttachedMedia::DISPLAY_PRELOAD)
      @counted_seconds = HackatimeLink.sum(:counted_seconds)
      @attention = {
        "integrity_failed" => [ "Fraud check failed", Project.integrity_failed.count ],
        "payout_held" => [ "Payout not released", Project.approved.where(released_at: nil).count ],
        "flagged" => [ "Flagged", Project.where.not(flagged_at: nil).count ]
      }
    end
  end
end
