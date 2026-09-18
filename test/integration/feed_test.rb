# frozen_string_literal: true

require "test_helper"

class FeedTest < ActionDispatch::IntegrationTest
  setup do
    @maker = create_user(username: "bramric")
    @viewer = create_user(username: "cornifer")
  end

  test "signed-out visitors are sent to sign in" do
    get feed_path
    assert_redirected_to root_path
  end

  test "the rail has a Feed link that is current on the feed" do
    sign_in_as @viewer
    get feed_path

    assert_response :success
    assert_select ".sidebar nav a[href=?][aria-current=?]", feed_path, "page"
    assert_select "nav[aria-label=Feed] a[aria-current=page]", text: "Explore"
  end

  test "explore ranks a devlogged project above a filled-out one above a bare draft" do
    bare = create_project(user: @maker, title: "Bare", demo_url: "", description: "Short.")
    bare.screenshot.purge
    full = create_project(user: @maker, title: "Full", description: "A" * 100)
    logged = create_shipped_project(user: @maker, title: "Logged")
    devlog = create_devlog(logged, body: "Wired the ledger up to the coins page, streaks count now too.")

    sign_in_as @viewer
    get feed_path

    titles = css_select(".feed-card__title").map { |h| h.text.strip }
    assert_equal %w[Logged Full Bare], titles
    assert_select "##{dom_id(logged)} ##{dom_id(devlog)} .devlog-body", text: /Wired the ledger/
    assert_select "##{dom_id(bare)}", text: /No devlogs yet/
  end

  test "a hidden owner's projects and taken-down projects stay out" do
    shown = create_project(user: @maker, title: "Shown")
    hidden = create_project(user: create_user(username: "quiet", profile_public: false), title: "Hidden")
    gone = create_project(user: @maker, title: "Gone")
    gone.update!(deleted_at: Time.current)

    sign_in_as @viewer
    get feed_path

    assert_select "##{dom_id(shown)}"
    assert_select "##{dom_id(hidden)}", count: 0
    assert_select "##{dom_id(gone)}", count: 0
  end

  test "for you holds followed projects and projects with a devlog you liked, nothing else" do
    followed = create_project(user: @maker, title: "Followed")
    liked = create_shipped_project(user: @maker, title: "Liked")
    liked_devlog = create_devlog(liked)
    other = create_project(user: @maker, title: "Other")

    @viewer.follow!(followed)
    @viewer.like!(liked_devlog)

    sign_in_as @viewer
    get for_you_feed_path

    assert_response :success
    assert_select "##{dom_id(followed)}"
    assert_select "##{dom_id(liked)}"
    assert_select "##{dom_id(other)}", count: 0
    assert_select "##{dom_id(followed)} form[action=?]", follow_path(@viewer.follows.sole), text: /Following/
  end

  test "an empty for you says what to do" do
    sign_in_as @viewer
    get for_you_feed_path

    assert_select "main h3", text: "Nothing here yet"
    assert_select "main", text: /Follow a project or like a devlog/
    assert_select "a[href=?]", feed_path, text: "Explore"
  end

  test "the feed pages" do
    22.times { |i| create_project(user: @maker, title: "Project #{i}") }

    sign_in_as @viewer
    get feed_path
    assert_select ".feed-card", count: 20
    assert_select "nav[aria-label=Pagination] a[rel=next]"

    get feed_path(page: 2)
    assert_select ".feed-card", count: 2
  end
end
