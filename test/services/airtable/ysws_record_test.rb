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

    test "patch_justification! replaces only the technical features field" do
      stub_airtable(record_url, { id: "recExp", fields: {} })

      with_ysws { YswsRecord.patch_justification!(@review, reasoning: "Corrected reasoning.") }

      assert_requested(:patch, record_url) do |request|
        fields = JSON.parse(request.body)["fields"]
        fields == { YswsRow::TECHNICAL_FIELD => "Corrected reasoning." }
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
  end
end
