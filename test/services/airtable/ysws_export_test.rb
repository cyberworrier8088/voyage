# frozen_string_literal: true

require "test_helper"

module Airtable
  class YswsExportTest < ActiveSupport::TestCase
    include ActiveJob::TestHelper

    setup do
      @project = create_shipped_project(user: create_user(slack_id: "U9"))
      @project.hackatime_links.create!(hackatime_project_name: "alpha",
                                       counted_seconds: 12 * 3600, ai_seconds: 3 * 3600)
      @reviewer = create_reviewer(slack_id: "UR1")
    end

    def with_ysws(base_id: "appYsws")
      config = Rails.application.config.airtable
      was = config.ysws_base_id
      config.ysws_base_id = base_id
      with_airtable { yield }
    ensure
      config.ysws_base_id = was
    end

    def ysws_url = airtable_url("/v0/appYsws/#{ERB::Util.url_encode('YSWS Project Submission')}")

    def approve!
      @project.approve!(reviewer: @reviewer, message: "Nice work.", justification: "Checked.",
                        hours: @project.next_hour_review(reviewer: @reviewer))
      @project.reload.hour_reviews.newest_first.first
    end

    test "an approved round is written with its hours and the reviewer's line" do
      review = approve!
      review.update!(approved_seconds: 8 * 3600, justification: "Two hours are unaccounted for.")
      stub_airtable(ysws_url, { "records" => [ { "id" => "rec1" } ] })

      with_ysws { YswsExport.call(review) }

      assert_requested :post, ysws_url do |request|
        fields = JSON.parse(request.body).dig("records", 0, "fields")
        fields["Override - Hours"] == 8.0 &&
          fields["Override - Hours Justification"] == "Two hours are unaccounted for." &&
          fields["Review"].include?("Reviewer Slack ID: UR1") &&
          fields["Review"].include?("Submitter Slack ID: U9") &&
          fields["Review"].include?("Hackatime projects: alpha") &&
          fields["Review"].include?("AI deflation: 2.0h off")
      end
      assert_equal "rec1", review.reload.airtable_record_id
      assert review.exported?
    end

    test "the row carries both links back into Voyage" do
      review = approve!
      stub_airtable(ysws_url, { "records" => [ { "id" => "rec1" } ] })

      with_ysws { YswsExport.call(review) }

      assert_requested :post, ysws_url do |request|
        template = JSON.parse(request.body).dig("records", 0, "fields", "Review")
        template.include?("/projects/#{@project.id}") &&
          template.include?("/review/projects/#{@project.id}")
      end
    end

    test "a reship's row points back at the round before it" do
      first = approve!
      first.update!(airtable_record_id: "recOld", exported_at: Time.current)
      @project.update!(status: :rejected)
      @project.hackatime_links.sole.update!(counted_seconds: 20 * 3600)
      @project.reload.ship!(actor: @project.user)
      second = approve!
      stub_airtable(ysws_url, { "records" => [ { "id" => "rec2" } ] })

      with_ysws { YswsExport.call(second) }

      assert_requested :post, ysws_url do |request|
        JSON.parse(request.body).dig("records", 0, "fields", "Review")
            .include?("Previous round: recOld")
      end
    end

    test "an already exported round is not written twice" do
      review = approve!
      review.update!(airtable_record_id: "rec1", exported_at: Time.current)

      with_ysws { assert_nil YswsExport.call(review) }
    end

    test "nothing is written when the YSWS base is not configured" do
      review = approve!

      assert_nil YswsExport.call(review)
      assert_not review.reload.exported?
    end

    test "the export runs once both stages have passed" do
      @project.update_columns(integrity_status: Project.integrity_statuses[:pending])
      review = approve!

      assert_not review.reload.exported?
      assert_no_enqueued_jobs only: YswsExportJob

      assert_enqueued_with job: YswsExportJob, args: [ review.id ] do
        @project.reload.record_integrity!(passed: true)
      end
    end
  end
end
