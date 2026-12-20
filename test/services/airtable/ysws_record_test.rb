# frozen_string_literal: true

require "test_helper"

module Airtable
  class YswsRecordTest < ActiveSupport::TestCase
    setup do
      @project = create_shipped_project
      @reviewer = create_reviewer
      @project.approve!(reviewer: @reviewer, message: "Good.", justification: nil,
                        hours: @project.next_hour_review(reviewer: @reviewer))
      @review = @project.reload.hour_reviews.sole
      @review.update!(airtable_record_id: "recExp", exported_at: Time.current)
    end

    def with_ysws(unified_prefix: nil)
      config = Rails.application.config.airtable
      was = [ config.ysws_base_id, config.unified_db_url_prefix ]
      config.ysws_base_id = "appYsws"
      config.unified_db_url_prefix = unified_prefix
      with_airtable { yield }
    ensure
      config.ysws_base_id, config.unified_db_url_prefix = was
    end

    def record_url = airtable_url("/v0/appYsws/#{ERB::Util.url_encode('YSWS Project Submission')}/recExp")

    test "fetch refuses a round that was never exported" do
      @review.update!(airtable_record_id: nil)

      assert_raises(ArgumentError) { with_ysws { YswsRecord.fetch(@review) } }
    end

    test "patch_corrections! writes only the cell behind the corrected field" do
      stub_airtable(record_url, { id: "recExp", fields: {} })
      @review.technical_features = "Corrected reasoning."

      with_ysws { YswsRecord.patch_corrections!(@review, { technical_features: "Corrected reasoning." }) }

      assert_requested(:patch, record_url) do |request|
        fields = JSON.parse(request.body)["fields"]
        fields == { YswsRow::TECHNICAL_FIELD => "Corrected reasoning." }
      end
    end

    test "add_hour_justification! inserts the line under the reviewer and keeps the rest of the cell" do
      @project.events.create!(actor: @reviewer, kind: :justified, visibility: :internal, body: "Commits match.")
      cell = "[SHIP REVIEW]\nDecided: 2026-10-01T00:00:00Z\nReviewer: Maker (UR1)\n\n[LINKS]\nhand-edited note"
      stub_airtable(record_url, { id: "recExp", fields: { YswsRow::ADDITIONAL_FIELD => cell } })

      dry = with_ysws { YswsRecord.add_hour_justification!(@review, dry_run: true) }
      assert_equal :added, dry
      assert_not_requested :patch, record_url

      assert_equal :added, with_ysws { YswsRecord.add_hour_justification!(@review) }
      assert_requested(:patch, record_url) do |request|
        written = JSON.parse(request.body)["fields"]
        File.write(Rails.root.join("tmp/ysws_hour_justification_backfill.json"), JSON.pretty_generate(written))
        written == { YswsRow::ADDITIONAL_FIELD =>
          "[SHIP REVIEW]\nDecided: 2026-10-01T00:00:00Z\nReviewer: Maker (UR1)\n" \
          "Hour justification: Commits match.\n\n[LINKS]\nhand-edited note" }
      end
    end

    test "add_hour_justification! writes nothing when the cell has the line, has no reviewer line, or no text exists" do
      assert_equal :no_text, with_ysws { YswsRecord.add_hour_justification!(@review) }

      @project.events.create!(actor: @reviewer, kind: :justified, visibility: :internal, body: "Commits match.")
      stub_airtable(record_url, { id: "recExp", fields: {
        YswsRow::ADDITIONAL_FIELD => "Reviewer: Maker (UR1)\nHour justification: Commits match." } })
      assert_equal :already_present, with_ysws { YswsRecord.add_hour_justification!(@review) }

      stub_airtable(record_url, { id: "recExp", fields: { YswsRow::ADDITIONAL_FIELD => "written by hand" } })
      assert_equal :no_reviewer_line, with_ysws { YswsRecord.add_hour_justification!(@review) }

      assert_not_requested :patch, record_url
    end

    test "the unified record field renders as a link via the prefix" do
      record = YswsRecord.new({ "id" => "recExp",
                                "fields" => { YswsRecord::UNIFIED_RECORD_FIELD => "recU1" } })

      with_ysws(unified_prefix: "https://airtable.com/appU/tblU/") do
        assert_equal "https://airtable.com/appU/tblU/recU1", record.unified_record_link
      end
    end

    test "a full URL in the unified record field is used verbatim" do
      record = YswsRecord.new({ "id" => "recExp",
                                "fields" => { YswsRecord::UNIFIED_RECORD_FIELD => "https://airtable.com/x" } })

      with_ysws { assert_equal "https://airtable.com/x", record.unified_record_link }
    end
  end
end
