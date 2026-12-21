# frozen_string_literal: true

require "test_helper"

module Hackatime
  class SnapshotFetchTest < ActiveSupport::TestCase
    include ActiveJob::TestHelper

    def stats_stub(query, seconds)
      stub_request(:get, %r{/api/v1/users/42/stats})
        .with(query: hash_including(query))
        .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                   body: { total_seconds: seconds }.to_json)
    end

    def languages_stub(query, totals)
      stub_request(:get, %r{/api/v1/users/42/stats})
        .with(query: hash_including(query.merge("features" => "languages")))
        .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                   body: { data: { languages: totals.map { |name, seconds| { name: name, total_seconds: seconds } } } }.to_json)
    end

    test "fetches each linked project for the ship's exact window, AI split included" do
      user = connected_user(hackatime_user_id: "42", hackatime_start_on: Date.new(2026, 7, 1))
      project = create_shipped_project(user: user, hackatime_names: %w[alpha beta])
      snapshot = project.current_ship_snapshot
      bounds = { "start_date" => "2026-07-01T00:00:00Z", "end_date" => snapshot.window_end_at.utc.iso8601 }
      stats_stub(bounds.merge("filter_by_project" => "alpha"), 7200)
      stats_stub(bounds.merge("filter_by_project" => "alpha", "filter_by_category" => "ai coding"), 1800)
      stats_stub(bounds.merge("filter_by_project" => "beta"), 600)
      stats_stub(bounds.merge("filter_by_project" => "beta", "filter_by_category" => "ai coding"), 0)
      stats_stub(bounds.merge("filter_by_project" => "alpha", "filter_by_category" => "timelapsing"), 1200)
      stats_stub(bounds.merge("filter_by_project" => "beta", "filter_by_category" => "timelapsing"), 0)
      stats_stub(bounds.merge("filter_by_project" => "alpha", "filter_by_category" => "designing,modelling"), 900)
      stats_stub(bounds.merge("filter_by_project" => "beta", "filter_by_category" => "designing,modelling"), 0)
      # 900s of designing and 1200s of timelapsing, 1500s together, so 600s were recorded by both.
      stats_stub(bounds.merge("filter_by_project" => "alpha", "filter_by_category" => "designing,modelling,timelapsing"), 1500)
      stats_stub(bounds.merge("filter_by_project" => "beta", "filter_by_category" => "designing,modelling,timelapsing"), 0)
      languages_stub(bounds.merge("filter_by_project" => "alpha"), "Aseprite" => 900, "Ruby" => 6300)
      languages_stub(bounds.merge("filter_by_project" => "beta"), "Ruby" => 600)

      assert SnapshotFetch.call(snapshot).ok?

      snapshot.reload
      assert snapshot.fetched?
      assert_equal 7800, snapshot.tracked_seconds
      assert_equal 1800, snapshot.ai_seconds
      assert_equal 900, snapshot.art_seconds
      assert_equal 1200, snapshot.lapse_seconds
      assert_equal 600, snapshot.art_overlap_seconds
      assert_equal [ { "name" => "alpha", "seconds" => 7200, "ai_seconds" => 1800, "art_seconds" => 900,
                       "art_languages" => { "Aseprite" => 900 }, "lapse_seconds" => 1200, "art_overlap_seconds" => 600 },
                     { "name" => "beta", "seconds" => 600, "ai_seconds" => 0, "art_seconds" => 0,
                       "art_languages" => {}, "lapse_seconds" => 0, "art_overlap_seconds" => 0 } ],
                   snapshot.links
    end

    test "Figma time recorded during a timelapse counts once" do
      user = connected_user(hackatime_user_id: "42", hackatime_start_on: Date.new(2026, 7, 1))
      project = create_shipped_project(user: user, hackatime_names: %w[alpha])
      snapshot = project.current_ship_snapshot
      bounds = { "filter_by_project" => "alpha" }
      stats_stub(bounds, 9 * 3600)
      stats_stub(bounds.merge("filter_by_category" => "ai coding"), 0)
      stats_stub(bounds.merge("filter_by_category" => "timelapsing"), 3 * 3600)
      # 3h of Aseprite plus 3h of Figma, and the Figma time all happened during the timelapse.
      stats_stub(bounds.merge("filter_by_category" => "designing,modelling"), 6 * 3600)
      stats_stub(bounds.merge("filter_by_category" => "designing,modelling,timelapsing"), 6 * 3600)
      languages_stub(bounds, "Aseprite" => 3 * 3600, "Figma" => 3 * 3600)

      assert SnapshotFetch.call(snapshot).ok?
      assert_equal 6 * 3600, snapshot.reload.art_seconds
      assert_equal 3 * 3600, snapshot.art_overlap_seconds
    end

    test "an answer without a language breakdown fails the fetch instead of reading as no art" do
      user = connected_user(hackatime_user_id: "42")
      project = create_shipped_project(user: user, hackatime_names: %w[alpha])
      stats_stub({}, 3600)

      result = SnapshotFetch.call(project.current_ship_snapshot)

      assert_not result.ok?
      assert_match "language breakdown", result.error
      assert_not project.current_ship_snapshot.reload.fetched?
    end

    test "a failed call leaves the snapshot unfetched with the error on it" do
      user = connected_user(hackatime_user_id: "42")
      project = create_shipped_project(user: user, hackatime_names: %w[alpha])
      stub_request(:get, %r{/api/v1/users/42/stats}).with(query: hash_including({}))
                                                     .to_return(status: 503)

      result = SnapshotFetch.call(project.current_ship_snapshot)

      assert_not result.ok?
      snapshot = project.current_ship_snapshot.reload
      assert_not snapshot.fetched?
      assert snapshot.failed?
      assert_equal 0, snapshot.tracked_seconds
    end

    test "an answer without a total is a failure, not zero hours" do
      user = connected_user(hackatime_user_id: "42")
      project = create_shipped_project(user: user, hackatime_names: %w[alpha])
      stub_request(:get, %r{/api/v1/users/42/stats}).with(query: hash_including({}))
                                                     .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                                                                body: { data: {} }.to_json)

      assert_not SnapshotFetch.call(project.current_ship_snapshot).ok?
      assert_not project.current_ship_snapshot.reload.fetched?
    end

    test "a ship with no links is fetched as zero without calling Hackatime" do
      project = create_shipped_project(user: create_user)
      project.current_ship_snapshot.update!(links: [], fetched_at: nil)

      assert SnapshotFetch.call(project.current_ship_snapshot).ok?
      assert project.current_ship_snapshot.reload.fetched?
      assert_not_requested :get, %r{/api/v1/users/}
    end

    test "without a Hackatime account id nothing is fetched" do
      user = connected_user(hackatime_user_id: nil)
      project = create_shipped_project(user: user, hackatime_names: %w[alpha])

      result = SnapshotFetch.call(project.current_ship_snapshot)

      assert_not result.ok?
      assert_match(/account id/, result.error)
    end

    test "shipping enqueues the fetch and the job survives a failed fetch" do
      user = connected_user(hackatime_user_id: "42")
      project = create_project(user: user, hackatime_names: %w[alpha])

      assert_enqueued_with(job: ShipSnapshotFetchJob) { project.ship!(actor: user) }

      stub_request(:get, %r{/api/v1/users/42/stats}).with(query: hash_including({}))
                                                     .to_return(status: 503)
      assert_nothing_raised { ShipSnapshotFetchJob.perform_now(project.reload.current_ship_snapshot.id) }
    end

    test "the job still fetches when the project is deleted before it runs" do
      user = connected_user(hackatime_user_id: "42")
      project = create_shipped_project(user: user, hackatime_names: %w[alpha])
      snapshot = project.current_ship_snapshot
      assert project.delete_by!(actor: user)
      stub_request(:get, %r{/api/v1/users/42/stats}).with(query: hash_including({}))
        .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                   body: { total_seconds: 600, data: { languages: [] } }.to_json)

      ShipSnapshotFetchJob.perform_now(snapshot.id)

      assert snapshot.reload.fetched?
      assert_equal 600, snapshot.tracked_seconds
    end
  end
end
