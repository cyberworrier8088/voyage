# frozen_string_literal: true

require "test_helper"

class FeedTest < ActionDispatch::IntegrationTest
  setup do
    @maker = create_user(username: "bramric")
    @viewer = create_user(username: "cornifer")
  end

  def devlog_at(project, at, body: "Wired the ledger up to the coins page, streaks count now too.")
    devlog = create_devlog(project, body: body)
    devlog.update_columns(created_at: at)
    devlog
  end

  def member = create_user(username: "m#{SecureRandom.hex(4)}")

  def card_ids = css_select(".feed-card").map { |card| card["id"] }

  def save_body(name)
    path = Rails.root.join("tmp/screenshots/#{name}.html")
    FileUtils.mkdir_p(path.dirname)
    File.write(path, response.body)
  end

  test "signed-out visitors are sent to sign in" do
    get feed_path
    assert_redirected_to root_path
  end

  test "latest shows one card per devlog, newest first, two per project at most" do
    busy = create_project(user: @maker, title: "Busy")
    quiet = create_project(user: member, title: "Quiet")
    busy_logs = 3.times.map { |i| devlog_at(busy, (i + 1).hours.ago) }
    quiet_log = devlog_at(quiet, 30.minutes.ago)

    sign_in_as @viewer
    get feed_path

    assert_equal [ quiet_log, busy_logs[0], busy_logs[1] ].map { |d| dom_id(d, :feed) }, card_ids
    assert_select ".feed-more", count: 0
    assert_select ".feed-end"
    save_body("feed-latest")
  end

  test "rejected devlogs, hidden owners and taken-down projects stay out" do
    shown = devlog_at(create_project(user: @maker), 1.hour.ago)
    rejected = devlog_at(create_project(user: member), 2.hours.ago)
    rejected.update_columns(status: Devlog.statuses[:rejected])
    gone_project = create_project(user: member)
    gone = devlog_at(gone_project, 3.hours.ago)
    gone_project.update!(deleted_at: Time.current)
    suspended = member
    banned = devlog_at(create_project(user: suspended), 4.hours.ago)
    suspended.update_column(:suspended_at, Time.current)
    hackatime_banned = member
    restricted = devlog_at(create_project(user: hackatime_banned), 5.hours.ago)
    hackatime_banned.update_column(:hackatime_trust_level, User::HACKATIME_BANNED_LEVEL)
    pardoned = member
    overridden = devlog_at(create_project(user: pardoned), 6.hours.ago)
    pardoned.update_columns(hackatime_trust_level: User::HACKATIME_BANNED_LEVEL, hackatime_ban_overridden_at: Time.current)
    DevlogComment.create!(devlog: shown, author: hackatime_banned, body: "hidden note from a banned account")

    sign_in_as @viewer
    get feed_path

    assert_equal [ dom_id(shown, :feed), dom_id(overridden, :feed) ], card_ids
    [ rejected, gone, banned, restricted ].each { |devlog| assert_select "##{dom_id(devlog, :feed)}", count: 0 }
    assert_no_match "hidden note from a banned account", response.body

    get projects_feed_path
    [ banned, restricted ].each { |devlog| assert_select "a[href=?]", project_path(devlog.project), count: 0 }
  end

  test "the home reel leaves out ships by hidden owners" do
    reviewer = create_reviewer
    shown, restricted, suspended = %w[Open Restricted Suspended].map do |title|
      create_shipped_project(user: member, title: "#{title} Ship").tap do |project|
        project.approve!(reviewer: reviewer, message: "Good.", justification: "Checks out.")
      end
    end
    restricted.user.update_column(:hackatime_trust_level, User::HACKATIME_BANNED_LEVEL)
    suspended.user.update_column(:suspended_at, Time.current)

    get root_path

    assert_select ".landing-reel__card p", text: /#{shown.title}/
    [ restricted, suspended ].each { |project| assert_no_match project.title, response.body }
  end

  test "latest scrolls by cursor, and a devlog posted mid-scroll does not shift the next page" do
    logs = 22.times.map do |i|
      devlog_at(create_project(user: member, title: "Project #{i}"), (i + 1).minutes.ago)
    end

    sign_in_as @viewer
    get feed_path
    assert_equal logs.first(20).map { |d| dom_id(d, :feed) }, card_ids
    frame = css_select("turbo-frame.feed-more").sole
    assert_equal "lazy", frame["loading"]

    devlog_at(create_project(user: member, title: "Late"), Time.current)

    get frame["src"], headers: { "Turbo-Frame" => frame["id"] }
    assert_select "turbo-frame##{frame['id']}"
    assert_equal logs.last(2).map { |d| dom_id(d, :feed) }, card_ids
    assert_select "turbo-frame.feed-more turbo-frame", count: 0
    assert_select "nav[aria-label=Feed]", count: 0
  end

  test "for you holds followed projects and people, and liking a devlog adds nothing" do
    followed = create_project(user: @maker, title: "Followed")
    followed_logs = 3.times.map { |i| devlog_at(followed, (i + 1).hours.ago) }
    person = create_user(username: "hornet")
    by_person = devlog_at(create_project(user: person, title: "Needle"), 5.hours.ago)
    liked = devlog_at(create_project(user: member, title: "Liked"), 6.hours.ago)

    @viewer.follow!(followed)
    @viewer.follow!(person)
    @viewer.like!(liked)

    sign_in_as @viewer
    get for_you_feed_path

    assert_equal (followed_logs + [ by_person ]).map { |d| dom_id(d, :feed) }, card_ids
    assert_select "##{dom_id(followed_logs.first, :feed)} form[action=?]", follow_path(@viewer.follows.find_by(followable: followed)),
                  text: /Following/
  end

  test "popular ranks the week's engagement and slots a new builder's first devlog fourth" do
    veterans = 4.times.map do |i|
      project = create_project(user: member, title: "Veteran #{i}")
      devlog_at(project, 20.days.ago)
      project
    end
    hot, warm, mild, cold = veterans.map.with_index { |project, i| devlog_at(project, (i + 1).hours.ago) }
    3.times { member.like!(hot) }
    2.times { member.like!(warm) }
    member.like!(mild)
    DevlogComment.create!(devlog: mild, author: hot.user, body: "nice")
    newcomer = devlog_at(create_project(user: create_user(username: "tiso"), title: "First"), 3.days.ago)
    stale = devlog_at(veterans.first, 10.days.ago)
    member.like!(stale)

    sign_in_as @viewer
    get popular_feed_path

    assert_equal [ hot, mild, warm, newcomer ].map { |d| dom_id(d, :feed) }, card_ids
    assert_select "##{dom_id(cold, :feed)}", count: 0
    assert_select "##{dom_id(stale, :feed)}", count: 0
    save_body("feed-popular")
  end

  test "projects lists projects without their review status" do
    bare = create_project(user: @maker, title: "Bare")
    create_shipped_project(user: @maker, title: "Shipped")

    sign_in_as @viewer
    get projects_feed_path

    assert_select "a[href=?]", project_path(bare), text: /Bare/
    assert_select "body", text: /Shipped/
    assert_select ".collection", text: /In review|Draft/, count: 0
  end

  test "liking from the feed swaps the button in place" do
    devlog = devlog_at(create_project(user: @maker), 1.hour.ago)

    sign_in_as @viewer
    post devlog_like_path(devlog), headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_response :success
    assert_select "turbo-stream[action=replace][target=?]", dom_id(devlog, :like)
    assert @viewer.likes?(devlog)
  end

  test "following from the feed swaps every button for that project" do
    project = create_project(user: @maker)

    sign_in_as @viewer
    post follows_path, params: { followable_type: "Project", followable_id: project.id },
                       headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_select "turbo-stream[action=replace][targets=?]", ".#{dom_id(project, :follow)}"
    assert @viewer.follows?(project)
  end
end
