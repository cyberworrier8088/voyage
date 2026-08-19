# frozen_string_literal: true

require "test_helper"

module Hackatime
  class RefresherTest < ActiveSupport::TestCase
    # The load-bearing test for the whole feature: time logged before the
    # admin-set start date must not reach a submission's total.
    test "counts only time from the user's start date onward" do
      user = connected_user(hackatime_start_on: Date.new(2026, 7, 1))
      project = create_project(user: user, hackatime_names: %w[alpha])

      # What Hackatime returns when correctly scoped to 2026-07-01: the
      # project has 400h lifetime but only 5h inside the window.
      stub_hackatime_projects([ { name: "alpha", total_seconds: 18_000 } ],
                              query: hash_including("start_date" => "2026-07-01"))
      stub_hackatime_hours(18_000, query: hash_including("start_date" => "2026-07-01"))

      assert Refresher.call(project).ok?
      assert_equal 18_000, project.reload.counted_seconds
    end

    test "uses the program default when the user has no override" do
      Setting.current.update!(default_hackatime_start_on: Date.new(2026, 5, 20))
      user = connected_user
      project = create_project(user: user, hackatime_names: %w[alpha])

      projects_stub = stub_hackatime_projects([ { name: "alpha", total_seconds: 60 } ],
                                              query: hash_including("start_date" => "2026-05-20"))
      stub_hackatime_hours(60, query: hash_including("start_date" => "2026-05-20"))

      Refresher.call(project)

      assert_requested projects_stub
    end

    test "a per-user override wins over the program default" do
      Setting.current.update!(default_hackatime_start_on: Date.new(2026, 5, 20))
      user = connected_user(hackatime_start_on: Date.new(2026, 8, 1))
      project = create_project(user: user, hackatime_names: %w[alpha])

      projects_stub = stub_hackatime_projects([ { name: "alpha", total_seconds: 60 } ],
                                              query: hash_including("start_date" => "2026-08-01"))
      stub_hackatime_hours(60, query: hash_including("start_date" => "2026-08-01"))

      Refresher.call(project)

      assert_requested projects_stub
    end

    test "zeroes a link Hackatime no longer reports" do
      user = connected_user
      project = create_project(user: user, hackatime_names: %w[alpha ghost])
      project.hackatime_links.each { |l| l.update!(counted_seconds: 9_999) }

      stub_hackatime_projects([ { name: "alpha", total_seconds: 600 } ])
      stub_hackatime_hours(600)

      Refresher.call(project)

      links = project.reload.hackatime_links.index_by(&:hackatime_project_name)

      assert_equal 600, links["alpha"].counted_seconds
      assert_equal 0, links["ghost"].counted_seconds, "a project that vanished must not keep its old total"
      assert_not_nil links["ghost"].counted_at
    end

    test "matches project names case-insensitively" do
      user = connected_user
      project = create_project(user: user, hackatime_names: %w[MyProject])

      stub_hackatime_projects([ { name: "myproject", total_seconds: 120 } ])
      stub_hackatime_hours(120)

      Refresher.call(project)

      assert_equal 120, project.reload.counted_seconds
    end

    test "surfaces the window inconsistency rather than hiding it" do
      user = connected_user(hackatime_start_on: Date.new(2026, 7, 1))
      project = create_project(user: user, hackatime_names: %w[alpha])

      stub_hackatime_projects([ { name: "alpha", total_seconds: 1_000_000 } ])
      stub_hackatime_hours(3600)

      result = Refresher.call(project)

      assert result.ok?
      assert result.suspect_window?
    end

    test "disconnects the user when the token is rejected" do
      user = connected_user
      project = create_project(user: user, hackatime_names: %w[alpha])

      stub_request(:get, %r{/api/v1/authenticated/projects}).to_return(status: 401)

      result = Refresher.call(project)

      assert_not result.ok?
      assert_not user.reload.hackatime_connected?
      assert_nil user.hackatime_access_token
    end

    test "fails softly when Hackatime is down, leaving cached numbers intact" do
      user = connected_user
      project = create_project(user: user, hackatime_names: %w[alpha])
      project.hackatime_links.first.update!(counted_seconds: 500)

      stub_request(:get, %r{/api/v1/authenticated/projects}).to_return(status: 503)

      result = Refresher.call(project)

      assert_not result.ok?
      assert_equal 500, project.reload.counted_seconds
    end

    test "does nothing without a Hackatime connection" do
      project = create_project(hackatime_names: %w[alpha])

      result = Refresher.call(project)

      assert_not result.ok?
      assert_match(/not connected/i, result.error)
    end

    test "a stats answer with no total in it leaves the AI seconds unknown" do
      user = connected_user
      project = create_project(user: user, hackatime_names: %w[alpha])
      stub_hackatime_projects([ { name: "alpha", total_seconds: 3600 } ])
      stub_hackatime_hours(3600)
      # What the endpoint answers when it has nothing for the account: an
      # envelope with no total in it.
      stub_request(:get, %r{/api/v1/users/[^/]+/stats})
        .with(query: hash_including({}))
        .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                   body: { data: {} }.to_json)

      assert Refresher.call(project).ok?
      assert_nil project.hackatime_links.sole.ai_seconds
      assert_not project.hackatime_links.sole.ai_split_known?
    end

    test "writes the AI seconds the filtered total answers" do
      user = connected_user
      project = create_project(user: user, hackatime_names: %w[alpha])
      stub_hackatime_projects([ { name: "alpha", total_seconds: 3600 } ])
      stub_hackatime_hours(3600)
      stub = stub_request(:get, %r{/api/v1/users/[^/]+/stats})
             .with(query: hash_including("total_seconds" => "true",
                                         "filter_by_category" => "ai_coding,ai",
                                         "filter_by_project" => "alpha"))
             .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                        body: { total_seconds: 1200 }.to_json)

      assert Refresher.call(project).ok?
      assert_equal 1200, project.hackatime_links.sole.ai_seconds
      assert_requested stub
    end
  end
end
