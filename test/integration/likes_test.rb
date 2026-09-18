# frozen_string_literal: true

require "test_helper"

class LikesTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_user(username: "bramric")
    @project = create_shipped_project(user: @owner)
    @devlog = create_devlog(@project)
    @fan = create_user(username: "cornifer")
  end

  test "signed-out visitors are sent to sign in" do
    post devlog_like_path(@devlog)
    assert_redirected_to root_path
  end

  test "liking and unliking a devlog from the feed comes back to the feed" do
    sign_in_as @fan

    post devlog_like_path(@devlog), headers: { "HTTP_REFERER" => feed_url }
    assert_redirected_to feed_url(anchor: dom_id(@devlog))
    assert @fan.likes?(@devlog)

    delete devlog_like_path(@devlog), headers: { "HTTP_REFERER" => feed_url }
    assert_redirected_to feed_url(anchor: dom_id(@devlog))
    assert_not @fan.likes?(@devlog)
  end

  test "a devlog on a hidden profile 404s rather than confirming it exists" do
    sign_in_as @fan
    @owner.update!(profile_public: false)

    post devlog_like_path(@devlog)
    assert_response :not_found
  end

  test "the public project page shows the like with its tally and pressed state" do
    sign_in_as @fan
    @fan.like!(@devlog)

    get project_path(@project)
    assert_select "##{dom_id(@devlog)} form[action=?] [aria-pressed=true]", devlog_like_path(@devlog), text: /Liked · 1/
  end

  test "a signed-out visitor sees the tally but no button" do
    @fan.like!(@devlog)

    get project_path(@project)
    assert_select "##{dom_id(@devlog)} [aria-pressed]", count: 0
    assert_select "##{dom_id(@devlog)} .tally", text: /1 like/
  end
end
