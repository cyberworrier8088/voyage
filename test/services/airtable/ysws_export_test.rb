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

    # The base posts a prize from this row, so what was built and where to send
    # it have to be on it.
    test "the row carries the submission and the address to post to" do
      @project.user.update!(name: "Hollow Knight", email: "knight@hallownest.example",
                            first_name: "Hollow", last_name: "Knight",
                            address_line_1: "1 Dirtmouth Way", address_line_2: "Above the well",
                            city: "Dirtmouth", state: "Hallownest", postal_code: "9000",
                            country: "AU", birthday: Date.new(2008, 2, 11))
      review = approve!

      fields = YswsRow.for(review)

      assert_equal @project.repo_url, fields["Code URL"]
      assert_equal @project.demo_url, fields["Playable URL"]
      assert_equal @project.description, fields["Description"]
      assert_equal "Hollow", fields["First Name"]
      assert_equal "Knight", fields["Last Name"]
      assert_equal "knight@hallownest.example", fields["Email"]
      assert_equal "1 Dirtmouth Way", fields["Address (Line 1)"]
      assert_equal "Above the well", fields["Address (Line 2)"]
      assert_equal "Dirtmouth", fields["City"]
      assert_equal "Hallownest", fields["State / Province"]
      assert_equal "9000", fields["Zip / Postal Code"]
      assert_equal "AU", fields["Country"]
      assert_equal "2008-02-11", fields["Birthday"]
      assert_match %r{/rails/active_storage/}, fields["Screenshot"].first[:url]
    end

    # A cell nobody has an answer for is left alone rather than blanked.
    test "the row leaves out what the identity vault never sent" do
      @project.user.update!(name: "Hornet", first_name: nil, last_name: nil, address_line_1: nil,
                            city: nil, state: nil, postal_code: nil, country: nil, birthday: nil)

      fields = YswsRow.for(approve!)

      assert_equal "Hornet", fields["First Name"]
      assert_not fields.key?("Address (Line 1)")
      assert_not fields.key?("Birthday")
    end

    test "an approved round is written with its hours and the reviewer's line" do
      review = approve!
      review.update!(approved_seconds: 8 * 3600, justification: "Two hours are unaccounted for.")
      stub_airtable(ysws_url, { "records" => [ { "id" => "rec1" } ] })

      with_ysws { YswsExport.call(review) }

      assert_requested :post, ysws_url do |request|
        fields = JSON.parse(request.body).dig("records", 0, "fields")
        justification = fields["Optional - Override Hours Spent Justification"]

        fields["Optional - Override Hours Spent"] == 8.0 &&
          justification.include?("[REVIEWER REASONING]\nTwo hours are unaccounted for." \
                                 "\n[END REVIEWER REASONING]") &&
          justification.include?("Reviewer: #{@reviewer.display_name} (UR1)") &&
          justification.include?("Submitter: #{@project.user.display_name} (U9)") &&
          justification.include?("Hackatime projects: alpha") &&
          justification.include?("[SHIP REVIEW]") &&
          justification.include?("AI deflation: 3.0h tracked as AI coding reduced to 1.0h") &&
          justification.include?("Reviewer adjustment: 8.0h of 10.0h reviewed approved (-2.0h)")
      end
      assert_equal "rec1", review.reload.airtable_record_id
      assert review.exported?
    end

    test "the row carries both links back into Voyage" do
      review = approve!
      stub_airtable(ysws_url, { "records" => [ { "id" => "rec1" } ] })

      with_ysws { YswsExport.call(review) }

      assert_requested :post, ysws_url do |request|
        template = JSON.parse(request.body)
                       .dig("records", 0, "fields", "Optional - Override Hours Spent Justification")
        template.include?("/projects/#{@project.id}") &&
          template.include?("/review/projects/#{@project.id}") &&
          template.match?(/Decided: \d{4}-\d\d-\d\dT/)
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
        JSON.parse(request.body)
            .dig("records", 0, "fields", "Optional - Override Hours Spent Justification")
            .include?("Previous round: recOld")
      end
    end

    test "an unadjusted round says so and carries nothing the reviewer did not write" do
      review = approve!
      stub_airtable(ysws_url, { "records" => [ { "id" => "rec1" } ] })

      with_ysws { YswsExport.call(review) }

      assert_requested :post, ysws_url do |request|
        justification = JSON.parse(request.body)
                            .dig("records", 0, "fields",
                                 "Optional - Override Hours Spent Justification")

        justification.include?("Reviewer adjustment: none, approved for the full 10.0h") &&
          justification.include?("[REVIEWER REASONING] nothing written") &&
          justification.exclude?("Nice work.")
      end
    end

    test "the integrity check is a block of its own, named as the participant sees it" do
      @project.update_columns(fraud_project_id: "joe-7",
                              integrity_status: Project.integrity_statuses[:passed],
                              integrity_trust_score: 91,
                              integrity_reason: "Time tracking is consistent.",
                              integrity_checked_at: Time.utc(2026, 8, 19, 10))
      review = approve!
      stub_airtable(ysws_url, { "records" => [ { "id" => "rec1" } ] })

      with_ysws { YswsExport.call(review) }

      assert_requested :post, ysws_url do |request|
        justification = JSON.parse(request.body)
                            .dig("records", 0, "fields",
                                 "Optional - Override Hours Spent Justification")

        justification.include?("[INTEGRITY CHECK]\nOutcome: passed, trust score 91") &&
          justification.include?("Completed: 2026-08-19T10:00:00Z") &&
          justification.include?("Check ID: joe-7") &&
          justification.include?("Note: Time tracking is consistent.") &&
          justification.exclude?("fraud")
      end
    end

    test "a reverted round is never written" do
      review = approve!
      @project.reload.revert!(actor: create_user(admin: true), reason: "Second pass failed.")

      with_ysws { assert_nil YswsExport.call(review.reload) }

      assert_not review.reload.exported?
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
