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
                   "Tracked 1h+", "Tracked 5h+", "Tracked 10h+", "Wrote a devlog", "Shipped", "Got an approval",
                   "Ordered from the shop" ], labels
  end

  test "funnel counts members by hours tracked on their projects, summed across days" do
    signup = Time.utc(2026, 9, 21, 12)
    { @returner => [ 6.hours, 4.hours ], @lapsed => [ 30.minutes, 30.minutes ],
      create_user(created_at: signup) => [ 5.hours - 1.second ], create_user(created_at: signup) => [],
      create_user(created_at: Time.utc(2026, 7, 1)) => [ 20.hours ] }.each do |user, days|
      days.each_with_index { |time, i| CodingDay.record!(user, on: Date.new(2026, 9, 22) + i, seconds: time) }
    end
    linked_late = create_user(created_at: signup)
    CodingDay.record!(linked_late, on: Date.new(2026, 9, 22), seconds: 1.hour)
    create_project(user: linked_late).hackatime_links.first.update!(counted_seconds: 3.hours)
    create_project(user: linked_late).hackatime_links.first.update!(counted_seconds: 2.hours)

    get admin_stats_path(tab: "funnel", range: "30d")
    assert_response :success
    save_body("funnel_tracked_hours")

    assert_equal [ "5", "4 · 80%", "2 · 40%", "1 · 20%" ],
                 funnel_steps.values_at("Signed up", "Tracked 1h+", "Tracked 5h+", "Tracked 10h+")
  end

  test "funnel shows first project page steps for members who signed up since tracking began" do
    FunnelEvent.create!(user: @returner, key: "first_project_form_shown", occurred_at: Time.utc(2026, 9, 30, 12))
    asked = create_user(created_at: Time.utc(2026, 10, 1, 12))
    create_tutorial_project(asked)
    %w[first_project_question_shown first_project_idea_yes first_project_form_shown].each do |key|
      FunnelEvent.create!(user: asked, key: key, occurred_at: Time.utc(2026, 10, 1, 13))
    end
    create_tutorial_project(create_user(created_at: Time.utc(2026, 10, 2, 12)))

    get admin_stats_path(tab: "funnel", range: "30d")
    assert_response :success
    save_body("funnel_first_project")

    assert_select "p", text: /Only counts members who signed up on or after 30 Sep/
    rows = css_select(".bar-list__row").to_h { |row| [ row.at(".bar-list__label").text, [ row.at(".tally"), row.at(".bar-list__note") ].compact.map(&:text).join(" ") ] }
    assert_equal [ "2 100%", "1 50%", "1 50%", "0 0%", "0 0%", "1 50%", "0 0%", "0 0%" ],
                 rows.values_at("Finished the tutorial", "Saw the project question", "Answered \"Yes!\"", "Answered \"Not yet :(\"",
                                "Picked a starter idea", "Saw the project form", "Form failed validation", "Created the project")

    get admin_stats_path(tab: "funnel", range: "custom", from: "2026-09-01", to: "2026-09-25")
    assert_select "h2", text: "No signups since tracking began"
  end

  test "funnel shows signed-out visitor counts before signup, by source and only for everyone" do
    { "landing_viewed" => 10, "email_entered" => 4, "sign_in_shown" => 2 }.each do |key, visitors|
      SignupStepCount.create!(on: "2026-09-19", key: key, utm_source: "hcannounce", visitors: visitors)
    end
    SignupStepCount.create!(on: "2026-09-21", key: "landing_viewed", utm_source: "", visitors: 10)
    SignupStepCount.create!(on: "2026-08-01", key: "landing_viewed", utm_source: "", visitors: 99)
    @returner.update_columns(utm_source: "hcannounce")

    get admin_stats_path(tab: "funnel", range: "30d")
    assert_response :success
    save_body("funnel_before_signup")
    assert_select "p", text: /Each browser is counted once per step. Counting began 1 Aug./
    assert_equal [ "20 100%", "4 20%", "0 0%", "2 10%", "2 10%" ],
                 bar_rows.values_at("Visited the landing page", "Entered an email", "Picked a username", "Saw the sign-in form", "Created an account")
    assert_equal [ "Visited the landing page", "Entered an email", "Skipped the story", "Picked a username",
                   "Answered the experience question", "Accepted the first quest", "Saw the sign-in form", "Created an account" ],
                 css_select(".bar-list__label").map(&:text).first(8)

    get admin_stats_path(tab: "funnel", range: "30d", source: "hcannounce")
    assert_equal [ "10 100%", "1 10%" ], bar_rows.values_at("Visited the landing page", "Created an account")

    get admin_stats_path(tab: "funnel", range: "30d", segment: "beginner")
    assert_nil bar_rows["Visited the landing page"]

    get admin_stats_path(tab: "funnel", range: "today")
    assert_select "h2", text: "No visitor counts for this range yet"
  end

  test "funnel step timing compares the range with the previous one for members old enough" do
    fast = create_user(created_at: Time.utc(2026, 10, 1, 12))
    create_project(user: fast, created_at: Time.utc(2026, 10, 1, 12, 30))
    slow = create_user(created_at: Time.utc(2026, 10, 2, 12))
    create_project(user: slow, created_at: Time.utc(2026, 10, 3))
    create_user(created_at: TODAY - 30.minutes)
    create_user(created_at: Time.utc(2026, 9, 25, 12))
    unknown = create_user(created_at: Time.utc(2026, 10, 2, 12), hackatime_access_token: "tok")
    unknown.update_columns(hackatime_connected_at: nil)

    get admin_stats_path(tab: "funnel", range: "7d")
    assert_response :success
    save_body("funnel_step_timing")

    rows = css_select("table tbody tr").to_h { |row| row.css("td").map { it.text.squish }.then { [ it.first, it.drop(1) ] } }
    assert_equal [ "33% 1/3", "0% 0/1", "67% 2/3", "0% 0/1" ], rows.fetch("Created a project")
    assert_equal [ "0% 0/2", "0% 0/1", "0% 0/2", "0% 0/1" ], rows.fetch("Linked Hackatime")
  end

  test "a source narrows every figure to members from that utm_source" do
    @returner.update_columns(utm_source: "hcannounce")

    get admin_stats_path(tab: "funnel", range: "30d", source: "hcannounce")
    assert_select "select[name=source] option[selected]", text: "hcannounce"
    assert_equal "1", funnel_steps.fetch("Signed up")
    assert_equal "1 · 100%", funnel_steps.fetch("Shipped")
    assert_select "a.tab[href*=?]", "source=hcannounce"

    get admin_stats_path(tab: "funnel", range: "30d", source: "none")
    assert_equal "1", funnel_steps.fetch("Signed up")
    assert_equal "0 · 0%", funnel_steps.fetch("Shipped")

    get admin_stats_path(tab: "funnel", range: "30d", source: "nope")
    assert_equal "2", funnel_steps.fetch("Signed up")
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
    assert_equal [ "Active", "Coded 15m+", "Signups" ], css_select(".line-chart__legend li").map { |item| item.text.strip }
    assert_select ".line-chart svg text", text: "Active", count: 0

    get admin_stats_path(tab: "engagement")
    assert_response :success
    save_body("engagement")
    active = css_select(".stat").find { |stat| stat.at(".stat__label").text == "Active members" }
    assert_equal "2", active.at(".stat__value").text
  end

  test "coding DAU counts members with 15 minutes on Voyage-linked Hackatime projects each New York day" do
    coder = connected_user(time_zone: "Australia/Sydney")
    create_project(user: coder, hackatime_names: %w[engine])
    light = connected_user(created_at: Time.utc(2026, 9, 20, 12))
    create_project(user: light, hackatime_names: %w[voyage-thing])
    unlinked = connected_user
    stub_hackatime_ai_seconds(20 * 60, account: coder.hackatime_user_id)
    stub_hackatime_ai_seconds(10 * 60, account: light.hackatime_user_id)

    CodingDaysSyncJob.perform_now

    new_york_day = Time.find_zone("America/New_York").local(2026, 10, 6)
    assert_requested :get, %r{/users/#{coder.hackatime_user_id}/stats},
                     query: hash_including("filter_by_project" => "engine",
                                           "start_date" => new_york_day.utc.iso8601,
                                           "end_date" => new_york_day.end_of_day.utc.iso8601)
    assert_equal({ Date.new(2026, 10, 6) => 1200, Date.new(2026, 10, 5) => 1200 }, coder.coding_days.pluck(:on, :seconds).to_h)
    assert_equal 2 + CodingDaysSyncJob::BACKFILL_DAYS_PER_RUN, light.coding_days.count, "today, yesterday and a week of older days"
    assert_empty unlinked.coding_days

    get admin_stats_path
    save_body("activity_coding")
    coded = css_select(".stat").find { |stat| stat.at(".stat__label").text == "Coded 15m+ today" }
    assert_equal [ "1", "1 yesterday" ], [ coded.at(".stat__value").text, coded.at(".stat__hint").text ]
    assert_match "15 minutes", coded.at("[role=tooltip]").text
  end

  test "today is the New York date, even after midnight UTC" do
    travel_to Time.utc(2026, 10, 7, 2) do
      VisitDay.create!(user: @returner, on: "2026-10-06")

      get admin_stats_path
      active = css_select(".stat").find { |stat| stat.at(".stat__label").text == "Active today" }
      assert_equal "1", active.at(".stat__value").text
    end
  end

  test "unknown filter values fall back to the defaults" do
    get admin_stats_path(tab: "nope", range: "999d", segment: "robots")
    assert_response :success
    assert_select "a.tab.is-current", text: "Activity"
  end

  test "a custom range limits the figures and the chart to its dates" do
    late = create_user(created_at: Time.utc(2026, 10, 1, 12))
    VisitDay.create!(user: late, on: "2026-10-01")

    get admin_stats_path(range: "custom", from: "2026-09-20", to: "2026-09-21")
    save_body("activity_custom_range")

    assert_equal "2", stat("Signups").at(".stat__value").text
    assert_select "select[name=range] option[selected][value=custom]"
    assert_select "input[name=from][value='2026-09-20']"
    assert_select "input[name=to][value='2026-09-21']"
    assert_equal [ "20 Sep", "21 Sep" ], chart_points.fetch("labels")
    assert_equal [ %w[2 1], %w[0 0], %w[2 0] ], chart_points.fetch("series").map { |series| series.fetch("values") }
    assert_select "a.tab[href*='from=2026-09-20'][href*='to=2026-09-21'][href*='range=custom']", count: 6

    get admin_stats_path(tab: "engagement", range: "custom", from: "2026-09-22", to: "2026-09-30")
    assert_equal "1", stat("Active members").at(".stat__value").text
  end

  test "yesterday and the last 7 days are ranges that end on their own last day" do
    newcomer = create_user(created_at: Time.utc(2026, 10, 5, 15))
    VisitDay.create!(user: newcomer, on: "2026-10-05")
    create_user(created_at: Time.utc(2026, 10, 6, 11))

    get admin_stats_path(range: "yesterday")
    save_body("activity_yesterday")
    assert_equal "1", stat("Signups").at(".stat__value").text
    assert_equal [ "5 Oct" ], chart_points.fetch("labels")
    assert_select ".line-chart circle.line-chart__point", count: 3

    get admin_stats_path(range: "7d")
    assert_equal "2", stat("Signups").at(".stat__value").text
    assert_equal [ "30 Sep", "6 Oct" ], chart_points.fetch("labels").values_at(0, -1)
  end

  test "a custom range that can't be read falls back to the last 30 days" do
    [ { from: "2026-09-21", to: "2026-09-20" }, { from: "soon", to: "2026-09-20" },
      { from: "2026-09-20", to: "2026-10-09" }, { from: "2026-09-20" } ].each do |dates|
      get admin_stats_path(range: "custom", **dates)
      assert_response :success
      assert_select "select[name=range] option[selected][value='30d']"
      assert_equal 30, chart_points.fetch("labels").size
    end
  end

  test "a custom range starts no earlier than the first signup" do
    get admin_stats_path(range: "custom", from: "0026-09-20", to: "2026-09-21")
    assert_response :success
    assert_equal [ "20 Sep", "21 Sep" ], chart_points.fetch("labels")
  end

  test "every tab renders for a one-day range and for one older than the kept online history" do
    Admin::StatsController::TABS.each_key do |tab|
      get admin_stats_path(tab: tab, range: "yesterday")
      assert_response :success
      save_body("#{tab}_yesterday")
    end

    get admin_stats_path(tab: "online", range: "custom", from: "2026-06-01", to: "2026-06-02")
    assert_response :success
    assert_empty chart_points.fetch("labels")
  end

  private

  def stat(label) = css_select(".stat").find { |stat| stat.at(".stat__label").text == label }

  def chart_points = JSON.parse(css_select(".line-chart").first["data-line-chart-points-value"])

  def funnel_steps
    css_select(".funnel__step").to_h do |step|
      [ step.at(".funnel__label").text, [ step.at(".tally"), step.at(".funnel__share") ].compact.map(&:text).join(" · ") ]
    end
  end

  def bar_rows
    css_select(".bar-list__row").to_h do |row|
      [ row.at(".bar-list__label").text, [ row.at(".tally"), row.at(".bar-list__note") ].compact.map(&:text).join(" ") ]
    end
  end

  def save_body(name)
    dir = Rails.root.join("tmp/screenshots")
    FileUtils.mkdir_p(dir)
    File.write(dir.join("admin_stats_#{name}.html"), response.body)
  end
end
