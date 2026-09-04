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

    test "fetch returns the record with every field" do
      stub_airtable(record_url, { id: "recExp", createdTime: "2026-09-01T00:00:00.000Z",
                                  fields: { "Email" => "a@b.c",
                                            YswsRecord::SUBMIT_FIELD => true } })

      record = with_ysws { YswsRecord.fetch(@review) }

      assert_equal "recExp", record.id
      assert record.submitted?
      assert_equal "a@b.c", record.fields["Email"]
    end

    test "fetch refuses a round that was never exported" do
      @review.update!(airtable_record_id: nil)

      assert_raises(ArgumentError) { with_ysws { YswsRecord.fetch(@review) } }
    end

    test "submit! ticks the checkbox and nothing else" do
      stub_airtable(record_url, { id: "recExp", fields: {} })

      with_ysws { YswsRecord.submit!(@review) }

      assert_requested(:patch, record_url) do |request|
        JSON.parse(request.body) ==
          { "fields" => { YswsRecord::SUBMIT_FIELD => true }, "typecast" => true }
      end
    end

    test "patch_justification! rewrites the whole templated justification" do
      stub_airtable(record_url, { id: "recExp", fields: {} })

      with_ysws { YswsRecord.patch_justification!(@review, reasoning: "Corrected reasoning.") }

      assert_requested(:patch, record_url) do |request|
        justification = JSON.parse(request.body).dig("fields", YswsRow::JUSTIFICATION_FIELD)
        justification.include?("[REVIEWER REASONING]\nCorrected reasoning.\n[END REVIEWER REASONING]") &&
          justification.include?("[SHIP REVIEW]") &&
          justification.include?("/review/unified_reviews/#{@review.id}")
      end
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

    test "an empty unified field means no link, not an error" do
      record = YswsRecord.new({ "id" => "recExp", "fields" => {} })

      with_ysws { assert_nil record.unified_record_link }
    end

    test "web_url is built from the resolved table id" do
      stub_airtable(airtable_url("/v0/meta/bases/appYsws/tables"),
                    { tables: [ { id: "tblY", name: "YSWS Project Submission" } ] })
      Rails.cache.delete("airtable/appYsws/table_id/YSWS Project Submission")

      record = YswsRecord.new({ "id" => "recExp", "fields" => {} })

      with_ysws { assert_equal "https://airtable.com/appYsws/tblY/recExp", record.web_url }
    ensure
      Rails.cache.delete("airtable/appYsws/table_id/YSWS Project Submission")
    end
  end
end
