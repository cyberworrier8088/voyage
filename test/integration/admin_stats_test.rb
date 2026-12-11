# frozen_string_literal: true

require "test_helper"

class AdminStatsTest < ActionDispatch::IntegrationTest
  TODAY = Time.utc(2026, 10, 6, 12)

  setup do
    travel_to TODAY
    signup = Time.utc(2026, 9, 20, 12)

    @returner = create_user(created_at: signup, experience_level: "beginner")
    create_shipped_project(user: @returner)
    [ "2026-09-20", "2026-09-21", "2026-09-28" ].each { |day| VisitDay.create!(user: @returner, on: day) }

    @lapsed = create_user(created_at: signup, experience_level: "experienced")
    VisitDay.create!(user: @lapsed, on: "2026-09-20")

    @admin = create_user(admin: true)
    sign_in_as(@admin)
  end

  teardown { travel_back }

  test "funnel counts members by the furthest step they reached" do
    get admin_stats_path(tab: "funnel", range: "30d")
    assert_response :success
    save_body("funnel")

    rows = funnel_steps
    assert_equal "2", rows.fetch("Signed up")
    assert_equal "1 · 50%", rows.fetch("Created a project")
    assert_equal "1 · 50%", rows.fetch("Shipped")
    assert_equal "0 · 0%", rows.fetch("Ordered from the shop")
  end

  test "funnel times onboarding, splits finished from skipped and credits referrers" do
    @returner.update_columns(onboarded_at: Time.utc(2026, 9, 22, 12), referrer_id: @admin.id)
    @lapsed.update_columns(onboarded_at: Time.utc(2026, 9, 22, 12), onboarding_skipped_at: Time.utc(2026, 9, 22, 12))
    stuck = create_user(created_at: Time.utc(2026, 9, 25), onboarding_step: :character)
    create_project(user: stuck, tutorial: true)

    get admin_stats_path(tab: "funnel", range: "30d")
    assert_response :success
    save_body("funnel_onboarding")

    steps = funnel_steps
    assert_equal "2 · 67%", steps.fetch("Finished onboarding")
    assert_select ".funnel__step", text: /Finished onboarding.*median 2\.0d/m
    assert_equal "1 · 33%", steps.fetch("Created a project")
    rows = css_select(".bar-list__row").to_h { |row| [ row.at(".bar-list__label").text, row.at(".tally").text ] }
    assert_equal "1", rows.fetch("Stopped at the experience question")
    assert_equal "1", rows.fetch("Skipped the story")
    assert_equal "1", rows.fetch("Finished the story")
    assert_equal "1", rows.fetch(@admin.display_name)
    assert_select "p", text: /1 came from a referral link \(33%\)/

    get admin_stats_path(tab: "funnel", range: "30d", segment: "skipped_onboarding")
    signed_up = css_select(".funnel__step").find { |row| row.at(".funnel__label").text == "Signed up" }
    assert_equal "1", signed_up.at(".tally").text

    get admin_user_path(@lapsed)
    assert_select "dd", text: /Skipped on/
  end

  test "funnel shows how far members got through the tutorial" do
    @returner.campaign_enrollments.create!(campaign: create_published_campaign, started_at: Time.current)
    create_tutorial_project(@returner)
    @returner.update_columns(tutorial_reward_declined_at: Time.current)
    create_tutorial_project(@lapsed, finished: false)

    get admin_stats_path(tab: "funnel", range: "30d")
    assert_response :success
    save_body("funnel_tutorial")

    labels = css_select(".funnel__step .funnel__label").map(&:text)
    rows = funnel_steps
    assert_equal "1 · 50%", rows.fetch("Joined a campaign")
    assert_equal "2 · 100%", rows.fetch("Started the tutorial")
    assert_equal "1 · 50%", rows.fetch("Finished the tutorial")
    assert_equal "1 · 50%", rows.fetch("Claimed or skipped the stickers")
    assert_equal "1 · 50%", rows.fetch("Shipped")
    assert_equal [ "Signed up", "Finished onboarding", "Started the tutorial", "Linked Hackatime", "Finished the tutorial",
                   "Claimed or skipped the stickers", "Took the tour", "Joined a campaign", "Created a project",
                   "Wrote a devlog", "Shipped", "Got an approval", "Ordered from the shop" ], labels
  end

  test "retention shows the share who came back, per window" do
    get admin_stats_path(tab: "retention")
    assert_response :success
    save_body("retention")

    assert_equal [ "50%", "50%", "—" ], css_select(".stat__value").map(&:text)
    assert_select "td", text: "14 Sep"
  end

  test "churn counts members who stopped coming back, by stage" do
    get admin_stats_path(tab: "churn")
    assert_response :success
    save_body("churn")

    lapsed = css_select(".stat").find { |stat| stat.at(".stat__label").text == "Lapsed" }
    assert_equal "1", lapsed.at(".stat__value").text
    stages = css_select(".bar-list__row").to_h { |row| [ row.at(".bar-list__label").text, row.at(".tally").text ] }
    assert_equal "1", stages.fetch("No project")
  end

  test "a segment narrows every figure to its members" do
    get admin_stats_path(tab: "funnel", range: "30d", segment: "beginner")
    signed_up = css_select(".funnel__step").find { |row| row.at(".funnel__label").text == "Signed up" }
    assert_equal "1", signed_up.at(".tally").text
  end

  test "activity and engagement tabs render, staff left out" do
    get admin_stats_path
    assert_response :success
    save_body("activity")
    assert_select ".line-chart svg[role=img]"

    get admin_stats_path(tab: "engagement")
    assert_response :success
    save_body("engagement")
    active = css_select(".stat").find { |stat| stat.at(".stat__label").text == "Active members" }
    assert_equal "2", active.at(".stat__value").text
  end

  test "coding DAU counts members with 15 minutes on Voyage-linked Hackatime projects that day" do
    coder = connected_user(time_zone: "Australia/Sydney")
    create_project(user: coder, hackatime_names: %w[engine])
    side_project = connected_user
    create_project(user: side_project, hackatime_names: %w[voyage-thing])
    short_day = connected_user
    create_project(user: short_day, hackatime_names: %w[tiny])

    stub_hackatime_hours(40 * 60)
    stub_hackatime_ai_seconds(20 * 60, account: coder.hackatime_user_id)
    stub_hackatime_ai_seconds(10 * 60, account: side_project.hackatime_user_id)
    [ coder, side_project ].each { |user| Streaks::Backfill.call(user, limit: 1) }
    stub_hackatime_hours(10 * 60)
    Streaks::Backfill.call(short_day, limit: 1)

    sydney_day = Time.find_zone("Australia/Sydney").local(2026, 10, 6)
    assert_requested :get, %r{/users/#{coder.hackatime_user_id}/stats},
                     query: hash_including("filter_by_project" => "engine",
                                           "start_date" => sydney_day.utc.iso8601,
                                           "end_date" => sydney_day.end_of_day.utc.iso8601)
    assert_not_requested :get, %r{/users/#{short_day.hackatime_user_id}/stats}
    assert_equal [ 20 * 60, 10 * 60, 0 ],
                 [ coder, side_project, short_day ].map { |user| user.activity_days.sole.linked_seconds }

    ActivityDay.where(user: coder).update_all(on: "2026-10-06")
    get admin_stats_path
    save_body("activity_coding")
    coded = css_select(".stat").find { |stat| stat.at(".stat__label").text == "Coded 15m+ today" }
    assert_equal "1", coded.at(".stat__value").text
  end

  test "unknown filter values fall back to the defaults" do
    get admin_stats_path(tab: "nope", range: "999d", segment: "robots")
    assert_response :success
    assert_select "a.tab.is-current", text: "Activity"
  end

  private

  def funnel_steps
    css_select(".funnel__step").to_h do |step|
      [ step.at(".funnel__label").text, [ step.at(".tally"), step.at(".funnel__share") ].compact.map(&:text).join(" · ") ]
    end
  end

  def save_body(name)
    dir = Rails.root.join("tmp/screenshots")
    FileUtils.mkdir_p(dir)
    File.write(dir.join("admin_stats_#{name}.html"), response.body)
  end
end
