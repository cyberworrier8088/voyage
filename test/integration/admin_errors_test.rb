# frozen_string_literal: true

require "test_helper"

# The failures an admin has to do something about, on the page where they
# already are. Super admins only: reports carry backtraces and the seams of
# the system, so an ordinary admin gets bounced (see AdminAccessTest).
class AdminErrorsTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @admin = create_user(role: :super_admin)
    sign_in_as @admin
  end

  test "an open failure is on the errors page and on the overview" do
    ErrorReport.record(source: "YswsExportJob", message: "Airtable said no")

    get admin_error_reports_path
    assert_response :success
    assert_select "body", text: /YswsExportJob/
    assert_select "body", text: /Airtable said no/

    get admin_root_path
    assert_select "body", text: /Airtable said no/
  end

  test "dismissing puts it away without deleting it" do
    report = ErrorReport.record(source: "YswsExportJob", message: "Airtable said no")

    delete admin_error_report_path(report)

    assert_redirected_to admin_error_reports_path
    assert report.reload.dismissed?
    assert_empty ErrorReport.open
  end

  test "an admin can dismiss the lot" do
    ErrorReport.record(source: "YswsExportJob", message: "Airtable said no")
    ErrorReport.record(source: "Fraud::Submitter", message: "Joe said no")

    delete destroy_all_admin_error_reports_path

    assert_empty ErrorReport.open
  end

  test "a reviewer cannot see it" do
    sign_in_as create_reviewer

    get admin_error_reports_path

    assert_response :not_found
  end

  test "an export that gives up leaves a row behind" do
    project = create_shipped_project
    review = HourReview.create!(project: project, reviewer: @admin, tracked_seconds: 3600,
                                computed_seconds: 3600, approved_seconds: 3600)

    url = airtable_url("/v0/appYsws/#{ERB::Util.url_encode('YSWS Project Submission')}")
    stub_airtable(url, { "error" => "server" }, status: 500)
    config = Rails.application.config.airtable
    config.ysws_base_id = "appYsws"

    begin
      # `retry_on` with a block does not re-raise once the goes are used up,
      # which is the whole reason the row has to exist.
      with_airtable { perform_enqueued_jobs { YswsExportJob.perform_later(review.id) } }
    ensure
      config.ysws_base_id = nil
    end

    report = ErrorReport.open.find { |r| r.source == "YswsExportJob" }
    assert report, "the export gave up without saying so"
    assert_equal review, report.subject
  end
end
