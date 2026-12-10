# frozen_string_literal: true

require "test_helper"

class TodaySyncTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
  end

  teardown { Rails.cache = @cache }

  test "opening the overview pulls today's time once per interval, and stops once today counts" do
    user = sign_in_as(create_user(hackatime_access_token: "ht_live", streak_days: 3))

    get overview_path
    assert_match "Nothing tracked yet today", response.body
    assert_enqueued_jobs 1, only: StreakTodaySyncJob

    get overview_path
    assert_enqueued_jobs 1, only: StreakTodaySyncJob

    stub_hackatime_hours(3600)
    perform_enqueued_jobs(only: StreakTodaySyncJob)
    assert user.activity_days.find_by(on: user.today)&.qualified?

    travel StreakTodaySyncJob::INTERVAL + 1.second do
      get overview_path
      assert_no_match "Nothing tracked yet today", response.body
      assert_no_enqueued_jobs only: StreakTodaySyncJob
    end

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/today_sync_overview.html"), response.body)
  end

  test "a member without Hackatime enqueues nothing" do
    sign_in_as(create_user(streak_days: 3))

    get overview_path
    assert_no_enqueued_jobs only: StreakTodaySyncJob
  end

  test "the owner's project page refreshes linked time once per interval; visitors don't trigger it" do
    owner = create_user(hackatime_access_token: "ht_live")
    project = create_project(user: owner)

    sign_in_as(create_user)
    get project_path(project)
    assert_no_enqueued_jobs only: HackatimeRefreshJob

    sign_in_as(owner)
    get project_path(project)
    get project_path(project)
    assert_enqueued_jobs 1, only: HackatimeRefreshJob

    travel HackatimeRefreshJob::INTERVAL + 1.second do
      get project_path(project)
      assert_enqueued_jobs 2, only: HackatimeRefreshJob
    end
  end
end
