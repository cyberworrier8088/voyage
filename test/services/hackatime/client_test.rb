# frozen_string_literal: true

require "test_helper"

module Hackatime
  class ClientTest < ActiveSupport::TestCase
    setup { @client = Client.new("tok") }

    test "omits the start date when none is given" do
      stub = stub_request(:get, hackatime_url("/api/v1/authenticated/projects"))
             .with(query: { "include_archived" => "false" })
             .to_return(status: 200, body: [].to_json, headers: { "Content-Type" => "application/json" })

      @client.projects

      assert_requested stub
    end

    test "parses a bare array response" do
      stub_request(:get, hackatime_url("/api/v1/authenticated/projects"))
        .with(query: hash_including({}))
        .to_return(status: 200,
                   body: [ { name: "alpha", total_seconds: 7200, languages: [ "Ruby" ], archived: false } ].to_json,
                   headers: { "Content-Type" => "application/json" })

      project = @client.projects.first

      assert_equal "alpha", project.name
      assert_equal 7200, project.total_seconds
      assert_in_delta 2.0, project.hours, 0.01
      assert_equal [ "Ruby" ], project.languages
      assert_not project.archived
    end

    test "windowed reports consistent when the per-project sum fits the account total" do
      stub_hackatime_projects([ { name: "alpha", total_seconds: 3600 }, { name: "beta", total_seconds: 1800 } ])
      stub_hackatime_hours(5400)

      result = @client.windowed(start_date: Date.new(2026, 6, 1))

      assert result[:consistent]
      assert_equal 5400, result[:project_seconds]
      assert_equal 5400, result[:account_seconds]
    end

    test "reads the total out of a data envelope too" do
      stub_request(:get, hackatime_url("/api/v1/users/10/stats"))
        .with(query: hash_including({}))
        .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                   body: { data: { total_seconds: 1800 } }.to_json)

      assert_equal 1800, @client.category_seconds(10, categories: [ "ai coding" ])
    end

    test "refuses to ask without a category to filter by" do
      assert_raises(Client::Error) { @client.category_seconds(10, categories: []) }
    end
  end
end
