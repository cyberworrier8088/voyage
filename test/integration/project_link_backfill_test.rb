# frozen_string_literal: true

require "test_helper"

class ProjectLinkBackfillTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  test "linking a Hackatime project counts earlier days of the week toward the weekly hours quest" do
    travel_to Time.utc(2026, 12, 16, 12) do
      user = connected_user(hackatime_start_on: Date.new(2026, 12, 9))
      project = create_project(user: user, hackatime_names: [])
      stub_hackatime_projects([ { name: "boat", total_seconds: 6.hours.to_i } ])
      stub_hackatime_ai_seconds(2.hours.to_i, account: user.hackatime_user_id)
      sign_in_as(user)

      perform_enqueued_jobs(only: StreaksBackfillJob) do
        patch project_path(project), params: { project: { hackatime_project_names: [ "boat" ] } }
      end
      assert_redirected_to project_path(project)

      week = Quests::Weekly.week_of(user.today)..user.today
      assert_equal week.to_a, user.activity_days.where(on: week).order(:on).pluck(:on)
      assert WeeklyQuestCompletion.exists?(user: user, quest_key: "weekly_hours", week_of: week.first)

      get overview_path
      FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
      File.write(Rails.root.join("tmp/screenshots/project_link_backfill_overview.html"), response.body)
    end
  end

  test "saving a project without Hackatime connected doesn't queue a streak fetch" do
    user = create_user
    project = create_project(user: user, hackatime_names: [])
    sign_in_as(user)

    assert_no_enqueued_jobs(only: StreaksBackfillJob) do
      patch project_path(project), params: { project: { title: "A Boat" } }
    end
    assert_redirected_to project_path(project)
  end
end
