# frozen_string_literal: true

require "test_helper"

class DevlogStreakTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  def body = "Wired the ledger up to the coins page and fixed an off-by-one in the streak count."

  test "posting a devlog records today's tracked time for the streak straight away" do
    user = connected_user(created_at: Time.current)
    project = create_project(user: user, hackatime_names: %w[thing])
    stub_hackatime_ai_seconds(20.minutes.to_i, account: user.hackatime_user_id)
    sign_in_as(user)

    perform_enqueued_jobs(only: StreaksBackfillJob) do
      post project_devlogs_path(project), params: { devlog: { body: body } }
    end

    day = user.activity_days.find_by(on: user.today)
    assert_equal 20.minutes.to_i, day&.seconds
    assert day.qualified?

    get overview_path
    File.write(Rails.root.join("tmp/screenshots/devlog_streak_overview.html"), response.body)
  end

  test "posting a devlog without Hackatime connected doesn't queue a streak fetch" do
    user = create_user
    project = create_project(user: user, hackatime_names: %w[thing])
    project.hackatime_links.first.update!(counted_seconds: 8.hours.to_i)
    sign_in_as(user)

    assert_no_enqueued_jobs(only: StreaksBackfillJob) do
      post project_devlogs_path(project), params: { devlog: { body: body } }
    end
    assert_redirected_to project_path(project)
  end
end
