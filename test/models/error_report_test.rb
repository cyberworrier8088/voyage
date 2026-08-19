# frozen_string_literal: true

require "test_helper"

class ErrorReportTest < ActiveSupport::TestCase
  # Raised rather than built, so it comes back with a backtrace on it.
  def boom(message = "Airtable said no")
    raise Airtable::Client::Error, message
  rescue StandardError => e
    e
  end

  test "the same failure twice is one row with a count on it" do
    ErrorReport.record(source: "YswsExportJob", error: boom)
    ErrorReport.record(source: "YswsExportJob", error: boom)

    assert_equal 1, ErrorReport.count
    assert_equal 2, ErrorReport.sole.occurrences
  end

  test "the same failure about two records is still one row" do
    ErrorReport.record(source: "YswsExportJob", message: "review 12 never reached Airtable")
    ErrorReport.record(source: "YswsExportJob", message: "review 900 never reached Airtable")

    assert_equal 1, ErrorReport.count
  end

  test "two different failures are two rows" do
    ErrorReport.record(source: "YswsExportJob", message: "Airtable said no")
    ErrorReport.record(source: "Fraud::Submitter", message: "Airtable said no")

    assert_equal 2, ErrorReport.count
  end

  test "a failure that comes back is open again" do
    report = ErrorReport.record(source: "YswsExportJob", error: boom)
    report.dismiss!

    ErrorReport.record(source: "YswsExportJob", error: boom)

    assert_not report.reload.dismissed?
    assert_includes ErrorReport.open, report
  end

  test "it keeps what the failure was about" do
    project = create_shipped_project
    report = ErrorReport.record(source: "Fraud::Submitter", error: boom, subject: project)

    assert_equal project, report.subject
    assert_equal "Project ##{project.id}", report.subject_label
  end

  test "nothing to say is nothing recorded" do
    assert_nil ErrorReport.record(source: "YswsExportJob", message: " ")
    assert_equal 0, ErrorReport.count
  end

  test "a second sighting without a record or a backtrace keeps the first one's" do
    project = create_shipped_project
    ErrorReport.record(source: "Fraud::Submitter", error: boom, subject: project)

    ErrorReport.record(source: "Fraud::Submitter",
                       message: "Airtable::Client::Error: Airtable said no")

    report = ErrorReport.sole
    assert_equal project, report.subject
    assert report.details.present?
    assert_equal 2, report.occurrences
  end
end
