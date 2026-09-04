# frozen_string_literal: true

require "test_helper"

module Airtable
  class ClientTest < ActiveSupport::TestCase
    setup do
      Rails.application.config.airtable.pat = "pat-test"
      Rails.application.config.airtable.base_id = "appTest"
    end

    teardown do
      Rails.application.config.airtable.pat = nil
      Rails.application.config.airtable.base_id = nil
    end

    test "refuses to build without a token" do
      Rails.application.config.airtable.pat = nil

      assert_raises(Client::NotConfigured) { Client.new }
    end

    test "not configured without a base to write to" do
      Rails.application.config.airtable.base_id = nil

      assert_not Client.configured?
    end

    test "sends the token as a bearer header" do
      stub_airtable(airtable_records_url, { records: [] })

      Client.new.upsert(table: "Users", records: [ { "User ID" => "1" } ], merge_on: "User ID")

      assert_requested(:patch, airtable_records_url) do |request|
        request.headers["Authorization"] == "Bearer pat-test"
      end
    end

    test "an upsert merges on the named field and wraps each record" do
      stub_airtable(airtable_records_url, { records: [] })

      Client.new.upsert(table: "Users", merge_on: "User ID",
                        records: [ { "User ID" => "1" }, { "User ID" => "2" } ])

      assert_requested(:patch, airtable_records_url) do |request|
        body = JSON.parse(request.body)
        body["performUpsert"] == { "fieldsToMergeOn" => [ "User ID" ] } &&
          body["typecast"] == true &&
          body["records"] == [ { "fields" => { "User ID" => "1" } },
                              { "fields" => { "User ID" => "2" } } ]
      end
    end

    test "refuses more records than one write takes" do
      records = Array.new(Client::BATCH_SIZE + 1) { |i| { "User ID" => i.to_s } }

      assert_raises(Client::Error) do
        Client.new.upsert(table: "Users", records: records, merge_on: "User ID")
      end
    end

    test "a rate limit carries how long to wait" do
      stub_airtable(airtable_records_url, {}, status: 429, headers: { "Retry-After" => "17" })

      error = assert_raises(Client::RateLimited) do
        Client.new.upsert(table: "Users", records: [ {} ], merge_on: "User ID")
      end
      assert_equal 17, error.retry_after
    end

    test "a rate limit with no header falls back to the documented pause" do
      stub_airtable(airtable_records_url, {}, status: 429)

      error = assert_raises(Client::RateLimited) do
        Client.new.upsert(table: "Users", records: [ {} ], merge_on: "User ID")
      end
      assert_equal Client::DEFAULT_RETRY_AFTER, error.retry_after
    end

    test "a refusal carries its type" do
      stub_airtable(airtable_records_url,
                    { error: { type: "UNKNOWN_FIELD_NAME", message: "Loops - voyageNope" } },
                    status: 422)

      error = assert_raises(Client::Refused) do
        Client.new.upsert(table: "Users", records: [ {} ], merge_on: "User ID")
      end
      assert_equal "UNKNOWN_FIELD_NAME", error.type
    end

    test "a refusal whose error is a bare string still reads" do
      stub_airtable(airtable_records_url, { error: "NOT_FOUND" }, status: 404)

      error = assert_raises(Client::Refused) do
        Client.new.upsert(table: "Users", records: [ {} ], merge_on: "User ID")
      end
      assert_equal "NOT_FOUND", error.type
    end

    test "a timeout is an error and not a nil" do
      stub_request(:any, airtable_records_url).to_timeout

      assert_raises(Client::Error) do
        Client.new.upsert(table: "Users", records: [ {} ], merge_on: "User ID")
      end
    end

    test "a body that is not an object is an error" do
      stub_request(:any, airtable_records_url)
        .to_return(status: 200, body: "[]", headers: { "Content-Type" => "application/json" })

      assert_raises(Client::Error) do
        Client.new.upsert(table: "Users", records: [ {} ], merge_on: "User ID")
      end
    end

    test "reads one record back in full" do
      url = airtable_url("/v0/appTest/Users/recABC")
      stub_airtable(url, { id: "recABC", createdTime: "2026-01-01T00:00:00.000Z",
                           fields: { "Email" => "a@b.c" } })

      record = Client.new.record(table: "Users", id: "recABC")

      assert_equal "recABC", record["id"]
      assert_equal({ "Email" => "a@b.c" }, record["fields"])
    end

    test "a missing record surfaces as a refusal, not a nil" do
      url = airtable_url("/v0/appTest/Users/recGone")
      stub_airtable(url, { error: { type: "NOT_FOUND", message: "gone" } }, status: 404)

      error = assert_raises(Client::Refused) { Client.new.record(table: "Users", id: "recGone") }
      assert_equal "NOT_FOUND", error.type
    end

    test "updates one record's fields with typecast" do
      url = airtable_url("/v0/appTest/Users/recABC")
      stub_airtable(url, { id: "recABC", fields: {} })

      Client.new.update_record(table: "Users", id: "recABC", fields: { "Done" => true })

      assert_requested(:patch, url) do |request|
        JSON.parse(request.body) == { "fields" => { "Done" => true }, "typecast" => true }
      end
    end

    test "resolves and caches a table id by name" do
      url = airtable_url("/v0/meta/bases/appTest/tables")
      stub_airtable(url, { tables: [ { id: "tbl9", name: "Users" } ] })

      Rails.cache.delete("airtable/appTest/table_id/Users")

      assert_equal "tbl9", Client.new.table_id("Users")
    ensure
      Rails.cache.delete("airtable/appTest/table_id/Users")
    end

    test "lists the bases a token can see without a base id" do
      Rails.application.config.airtable.base_id = nil
      stub_airtable(airtable_url("/v0/meta/bases"),
                    { bases: [ { id: "appOne", name: "YSWS" } ] })

      assert_equal [ { "id" => "appOne", "name" => "YSWS" } ], Client.new.bases
    end

    test "reading the schema needs a base id" do
      Rails.application.config.airtable.base_id = nil

      assert_raises(Client::NotConfigured) { Client.new.tables }
    end

    test "creates a table with its fields in one call" do
      url = airtable_url("/v0/meta/bases/appTest/tables")
      stub_airtable(url, { id: "tbl1" })

      Client.new.create_table(name: "Users", fields: [ { name: "User ID", type: "singleLineText" } ])

      assert_requested(:post, url) do |request|
        JSON.parse(request.body) ==
          { "name" => "Users", "fields" => [ { "name" => "User ID", "type" => "singleLineText" } ] }
      end
    end

    test "adds one field to an existing table" do
      stub = stub_airtable(airtable_url("/v0/meta/bases/appTest/tables/tbl1/fields"), { id: "fld1" })

      Client.new.create_field(table_id: "tbl1", field: { name: "Country", type: "singleLineText" })

      assert_requested stub
    end
  end
end
