# frozen_string_literal: true

require "test_helper"

module Hackatime
  class ClientTest < ActiveSupport::TestCase
    setup { @client = Client.new("tok") }

    test "sends the start date to the projects endpoint" do
      stub = stub_hackatime_projects(
        [ { name: "alpha", total_seconds: 3600 } ],
        query: { "start_date" => "2026-06-01", "include_archived" => "false" }
      )

      @client.projects(start_date: Date.new(2026, 6, 1))

      assert_requested stub
    end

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

    test "parses an enveloped response" do
      stub_hackatime_projects([ { name: "beta", total_seconds: 60 } ])

      assert_equal [ "beta" ], @client.projects.map(&:name)
    end

    test "sends start and end dates to the hours endpoint" do
      stub = stub_hackatime_hours(1234, query: { "start_date" => "2026-06-01", "end_date" => "2026-06-30" })

      assert_equal 1234, @client.total_seconds(start_date: Date.new(2026, 6, 1), end_date: Date.new(2026, 6, 30))
      assert_requested stub
    end

    test "windowed reports consistent when the per-project sum fits the account total" do
      stub_hackatime_projects([ { name: "alpha", total_seconds: 3600 }, { name: "beta", total_seconds: 1800 } ])
      stub_hackatime_hours(5400)

      result = @client.windowed(start_date: Date.new(2026, 6, 1))

      assert result[:consistent]
      assert_equal 5400, result[:project_seconds]
      assert_equal 5400, result[:account_seconds]
    end

    test "windowed flags an inconsistency when projects look like lifetime totals" do
      # The projects endpoint ignored start_date and returned everything ever,
      # while /hours correctly returned only the windowed total.
      stub_hackatime_projects([ { name: "alpha", total_seconds: 360_000 } ])
      stub_hackatime_hours(3600)

      result = @client.windowed(start_date: Date.new(2026, 6, 1))

      assert_not result[:consistent], "should notice the per-project sum dwarfing the windowed total"
    end

    test "raises Unauthorized on a 401" do
      stub_request(:get, hackatime_url("/api/v1/authenticated/me")).to_return(status: 401)

      assert_raises(Client::Unauthorized) { @client.me }
    end

    test "raises Error on a server failure" do
      stub_request(:get, hackatime_url("/api/v1/authenticated/me")).to_return(status: 500)

      assert_raises(Client::Error) { @client.me }
    end

    # --- The AI split --------------------------------------------------------

    test "asks for the category split rather than a bare total" do
      stub = stub_request(:get, hackatime_url("/api/v1/users/10/stats"))
             .with(query: { "features" => "categories", "filter_by_project" => "alpha",
                            "start_date" => "2026-06-01" })
             .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                        body: { data: { categories: [ { name: "ai_coding", total_seconds: 900 } ] } }.to_json)

      assert_equal({ "ai_coding" => 900 },
                   @client.category_seconds(10, projects: [ "alpha" ],
                                                start_date: Date.new(2026, 6, 1)))
      assert_requested stub
    end

    # The live endpoint answers `{"total_seconds": n}` and nothing else when it
    # is asked for a total, and read as a split that answer is zero AI time on
    # every project there is.
    test "an answer with no categories in it is unknown, not zero" do
      stub_request(:get, hackatime_url("/api/v1/users/10/stats"))
        .with(query: hash_including({}))
        .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                   body: { data: { total_seconds: 7200 } }.to_json)

      assert_nil @client.category_seconds(10, projects: [ "alpha" ])
    end

    test "an empty category list is a split of none" do
      stub_request(:get, hackatime_url("/api/v1/users/10/stats"))
        .with(query: hash_including({}))
        .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                   body: { data: { categories: [] } }.to_json)

      assert_equal({}, @client.category_seconds(10, projects: [ "alpha" ]))
    end

    test "refuses to build without a token" do
      assert_raises(Client::Unauthorized) { Client.new(nil) }
    end
  end
end
