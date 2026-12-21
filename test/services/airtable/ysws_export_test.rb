# frozen_string_literal: true

require "test_helper"

module Airtable
  class YswsExportTest < ActiveSupport::TestCase
    include ActiveJob::TestHelper

    setup do
      @project = create_shipped_project(user: create_user(slack_id: "U9"), hackatime_names: %w[alpha])
      record_ship_hours(@project, seconds: 12 * 3600, ai_seconds: 3 * 3600)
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

    def approve!(justification: "Checked.")
      @project.approve!(reviewer: @reviewer, message: "Nice work.", justification: justification,
                        hours: @project.next_hour_review(reviewer: @reviewer))
      @project.reload.hour_reviews.newest_first.first
    end

    test "the row leaves out what the identity vault never sent" do
      @project.user.update!(name: "Hornet", first_name: nil, last_name: nil, address_line_1: nil,
                            city: nil, state: nil, postal_code: nil, country: nil, birthday: nil)

      fields = YswsRow.for(approve!)

      assert_equal "Hornet", fields["First Name"]
      assert_not fields.key?("Address (Line 1)")
      assert_not fields.key?("Birthday")
    end

    test "the row takes the name from the shipping address when the account has none" do
      @project.user.update!(name: nil, first_name: nil, last_name: nil,
                            address_first_name: "Corrin", address_last_name: "Mapwright")

      fields = YswsRow.for(approve!)

      assert_equal "Corrin", fields["First Name"]
      assert_equal "Mapwright", fields["Last Name"]
    end

    test "the row prefers the account name over the shipping address name" do
      @project.user.update!(first_name: "Hornet", last_name: "Weaver",
                            address_first_name: "Corrin", address_last_name: "Mapwright")

      fields = YswsRow.for(approve!)

      assert_equal "Hornet", fields["First Name"]
      assert_equal "Weaver", fields["Last Name"]
    end

    test "an approved round is written with its hours and the reviewer's line" do
      @project.current_ship_snapshot.update!(window_start_at: Time.zone.local(2026, 7, 1))
      review = approve!
      review.update!(approved_seconds: 8 * 3600, justification: "Two hours are unaccounted for.",
                     technical_features: "Incremental canvas redraw.")
      stub_airtable(ysws_url, { "records" => [ { "id" => "rec1" } ] })

      with_ysws { YswsExport.call(review) }

      assert_requested :post, ysws_url do |request|
        fields = JSON.parse(request.body).dig("records", 0, "fields")
        additional = fields["Justification - Additional Justification"]
        deflation = fields["Justification - Deflation Justification"]

        fields["Optional - Override Hours Spent"] == 8.0 &&
          fields.key?("Optional - Override Hours Spent Justification") == false &&
          fields["Justification - Specific Technical Features"] == "Incremental canvas redraw." &&
          fields["Justification - Hackatime Project Name(s) + Date Range(s)"]
            .start_with?("alpha 7/1/2026-") &&
          fields.key?("Justification - Alternate Tracking Method") == false &&
          fields["GitHub Username"] == "maker" &&
          fields.key?("Justification - Lapse Links, comma-separated") == false &&
          fields.key?("Optional - Override Duplicate Justification") == false &&
          additional.include?("Reviewer: #{@reviewer.display_name} (UR1)") &&
          additional.include?("Submitter: #{@project.user.display_name} (U9)") &&
          additional.include?("Hackatime projects: alpha") &&
          additional.include?("[SHIP REVIEW]") &&
          additional.include?("Hour justification: Checked.") &&
          deflation.include?("AI deflation: 3.00h tracked as AI coding reduced to 1.00h") &&
          deflation.include?("Reviewer adjustment: 8.00h of 10.00h reviewed approved (-2.00h): " \
                             "Two hours are unaccounted for.")
      end
      assert_equal "rec1", review.reload.airtable_record_id
      assert review.exported?
    end

    test "the date range starts at the person's own start date when an admin set one" do
      Setting.current.update!(default_hackatime_start_on: Date.new(2026, 5, 1))
      user = create_user(slack_id: "USTARTDATE", hackatime_start_on: Date.new(2026, 8, 1))
      @project = create_shipped_project(user: user, hackatime_names: %w[alpha])
      record_ship_hours(@project, seconds: 3600)
      shipped = @project.shipped_at.strftime("%-m/%-d/%Y")

      fields = YswsRow.for(approve!)

      assert_equal "alpha 8/1/2026-#{shipped}",
                   fields["Justification - Hackatime Project Name(s) + Date Range(s)"]
    end

    test "a reship's row points back at the round before it and names it as a duplicate" do
      first = approve!
      first.update!(airtable_record_id: "recOld", exported_at: Time.current)
      @project.reload.ship!(actor: @project.user)
      record_ship_hours(@project, seconds: 20 * 3600)
      second = approve!
      stub_airtable(ysws_url, { "records" => [ { "id" => "rec2" } ] })
      stub_airtable("#{ysws_url}/recOld", { id: "recOld", fields: { "Automation - YSWS Record ID" => "recUNI1" } })

      with_ysws { YswsExport.call(second) }

      assert_requested :post, ysws_url do |request|
        fields = JSON.parse(request.body).dig("records", 0, "fields")
        first_ship = @project.ship_history.first.shipped_at.strftime("%-m/%-d/%Y")

        fields["Justification - Additional Justification"].include?("Previous round: recOld") &&
          fields["Justification - Hackatime Project Name(s) + Date Range(s)"].start_with?("alpha #{first_ship}-") &&
          fields["Optional - Override Duplicate Justification"] ==
            "This is a reship (overall ship #2 of this project). Previous ships:\n" \
            "Ship 1: http://localhost:3000/review/unified_reviews/#{first.id} recUNI1"
      end
    end

    test "each round's row carries only the hour justification written for that round" do
      first = approve!(justification: "Commits match the first ship.")
      @project.events.create!(actor: @reviewer, kind: :justified, visibility: :internal,
                              body: "Corrected after a return: rewritten features.")
      @project.reload.ship!(actor: @project.user)
      record_ship_hours(@project, seconds: 20 * 3600)
      second = approve!(justification: "Ten more hours of commits since.")

      first_row = YswsRow.for(first)["Justification - Additional Justification"]
      second_row = YswsRow.for(second)["Justification - Additional Justification"]
      File.write(Rails.root.join("tmp/ysws_hour_justification_rows.txt"), "#{first_row}\n\n---\n\n#{second_row}")

      assert_includes first_row, "Hour justification: Commits match the first ship."
      assert_not_includes first_row, "Ten more hours"
      assert_not_includes first_row, "Corrected after a return"
      assert_includes second_row, "Hour justification: Ten more hours of commits since."
      assert_not_includes second_row, "Commits match the first ship."
    end

    test "a ship approved after an earlier rejected ship is not written as a reship" do
      @project.reject!(reviewer: @reviewer, reason: "Add a demo.")
      @project.reload.ship!(actor: @project.user)
      record_ship_hours(@project, seconds: 20 * 3600)

      fields = YswsRow.for(approve!)
      File.write(Rails.root.join("tmp/ysws_rejected_then_approved_row.json"), JSON.pretty_generate(fields))

      assert_includes fields["Justification - Additional Justification"], "Reship: no"
      assert_not fields.key?("Optional - Override Duplicate Justification")
    end

    test "a ship after a reverted round whose row is still in the base is written as a reship" do
      first = approve!
      first.update_columns(airtable_record_id: "recOld", exported_at: Time.current, reverted_at: Time.current)
      @project.reload.ship!(actor: @project.user)
      record_ship_hours(@project, seconds: 20 * 3600)
      stub_airtable("#{ysws_url}/recOld", { id: "recOld", fields: {} })

      fields = with_ysws { YswsRow.for(approve!) }

      assert_includes fields["Justification - Additional Justification"], "Reship: yes (ship #2)"
      assert_includes fields["Optional - Override Duplicate Justification"], "recOld"
    end

    test "a reship whose earlier round was never exported still says so" do
      approve!
      @project.reload.ship!(actor: @project.user)
      record_ship_hours(@project, seconds: 20 * 3600)
      second = approve!
      stub_airtable(ysws_url, { "records" => [ { "id" => "rec2" } ] })

      with_ysws { YswsExport.call(second) }

      assert_requested :post, ysws_url do |request|
        JSON.parse(request.body).dig("records", 0, "fields", "Optional - Override Duplicate Justification")
            .end_with?("Ship 1: not approved, nothing exported")
      end
    end

    test "timelapses Lapse tied to the Hackatime project inside the window become links" do
      @project.current_ship_snapshot.update!(window_start_at: 10.days.ago)
      @project.user.update!(hackatime_user_id: "4821")
      shipped = @project.shipped_at
      stub_request(:get, "https://api.lapse.hackclub.com/api/hackatime/timelapsesForProject")
        .with(query: { hackatimeUserId: "4821", projectKey: "alpha" })
        .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                   body: { ok: true, data: { count: 3, timelapses: [
                     { id: "tl-late", createdAt: (shipped + 3.days).to_f * 1000, visibility: "PUBLIC" },
                     { id: "tl-two", createdAt: (shipped - 1.day).to_f * 1000, visibility: "UNLISTED" },
                     { id: "tl-one", createdAt: (shipped - 2.days).to_f * 1000, visibility: "PUBLIC" }
                   ] } }.to_json)
      review = approve!
      LapseClassification.create!(project: @project, lapse_id: "tl-one", kind: :hardware, duration_seconds: 600,
                                  recorded_at: shipped - 2.days)
      stub_airtable(ysws_url, { "records" => [ { "id" => "rec1" } ] })

      with_ysws { YswsExport.call(review) }

      assert_requested :post, ysws_url do |request|
        JSON.parse(request.body).dig("records", 0, "fields", "Justification - Lapse Links, comma-separated") ==
          "https://lapse.hackclub.com/timelapse/tl-one (tagged hardware), " \
          "https://lapse.hackclub.com/timelapse/tl-two (untagged)"
      end
    end

    test "a Lapse outage leaves the links cell empty rather than blocking the export" do
      @project.user.update!(hackatime_user_id: "4821")
      stub_request(:get, "https://api.lapse.hackclub.com/api/hackatime/timelapsesForProject")
        .with(query: hash_including({})).to_return(status: 502, body: "bad gateway")
      review = approve!
      stub_airtable(ysws_url, { "records" => [ { "id" => "rec1" } ] })

      with_ysws { YswsExport.call(review) }

      assert_requested :post, ysws_url do |request|
        JSON.parse(request.body).dig("records", 0, "fields").key?("Justification - Lapse Links, comma-separated") == false
      end
      assert review.reload.exported?
    end

    test "an unadjusted round says so and carries nothing the reviewer did not write" do
      review = approve!
      stub_airtable(ysws_url, { "records" => [ { "id" => "rec1" } ] })

      with_ysws { YswsExport.call(review) }

      assert_requested :post, ysws_url do |request|
        fields = JSON.parse(request.body).dig("records", 0, "fields")

        fields["Justification - Deflation Justification"]
          .include?("Reviewer adjustment: none, approved for the full 10.00h") &&
          fields["Justification - Specific Technical Features"] == "Nothing written by the reviewer." &&
          fields.values.grep(String).none? { |value| value.include?("Nice work.") }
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
                            .dig("records", 0, "fields", "Justification - Additional Justification")

        justification.include?("[INTEGRITY CHECK]\nOutcome: passed, trust score 91") &&
          justification.include?("Completed: 2026-08-19T10:00:00Z") &&
          justification.include?("Check ID: joe-7") &&
          justification.exclude?("Time tracking is consistent.") &&
          justification.exclude?("fraud")
      end
    end

    test "a reverted round is never written" do
      review = approve!
      @project.reload.revert!(actor: create_user(admin: true), reason: "Second pass failed.")

      with_ysws { assert_nil YswsExport.call(review.reload) }

      assert_not review.reload.exported?
    end

    test "a queued export skips a round whose payout was withheld after it was queued" do
      review = approve!
      assert @project.reload.reward_released?
      @project.withhold_reward!(reason: "Integrity check failed.")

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
