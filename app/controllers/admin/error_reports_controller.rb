# frozen_string_literal: true

module Admin
  # Dismiss is not delete — the row reopens if the same failure recurs.
  # Super admins only: a report's backtrace/URL/record is a map of internals
  # that plain admins shouldn't see (they just see error counts on the dashboard).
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
      redirect_to admin_error_reports_path, notice: "Dismissed. It comes back if it happens again."
    end

    def destroy_all
      count = ErrorReport.open.update_all(dismissed_at: Time.current)
      redirect_to admin_error_reports_path,
                  notice: "Dismissed #{count} #{'report'.pluralize(count)}."
    end
  end
end
