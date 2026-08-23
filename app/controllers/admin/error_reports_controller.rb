# frozen_string_literal: true

module Admin
  # The failures nobody was watching, and the one thing an admin can do about
  # them once they have: put them away. Dismissing is not deleting. The row
  # comes back if the same failure happens again.
  #
  # Super admins only, and deliberately: a report carries a backtrace, the URL
  # that produced it and the record it happened to, which is a map of the
  # system's seams. Plain admins see that errors exist on the dashboard; the
  # detail stays here.
  class ErrorReportsController < BaseController
    before_action :require_super_admin!

    PAGE = 100

    def index
      @open_count = ErrorReport.open.count
      @reports = ErrorReport.open.newest_first.limit(PAGE)
      @dismissed = ErrorReport.where.not(dismissed_at: nil).newest_first.limit(20)
    end

    def destroy
      ErrorReport.find(params[:id]).dismiss!
      redirect_to admin_error_reports_path, notice: "Put away. It will come back if it happens again."
    end

    def destroy_all
      count = ErrorReport.open.update_all(dismissed_at: Time.current)
      redirect_to admin_error_reports_path,
                  notice: "Put away #{count} #{'report'.pluralize(count)}."
    end
  end
end
