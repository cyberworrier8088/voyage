# frozen_string_literal: true

module Admin
  # Super admins only: a report's backtrace/URL/record is a map of internals that plain admins shouldn't see.
  class ErrorReportsController < BaseController
    before_action :require_super_admin!

    def index
      @reports = paginate(ErrorReport.open.newest_first, per: 25)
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
