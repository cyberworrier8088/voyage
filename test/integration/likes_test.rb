# frozen_string_literal: true

require "test_helper"

class LikesTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_user(username: "bramric")
    @project = create_shipped_project(user: @owner)
    @devlog = create_devlog(@project)
    @fan = create_user(username: "cornifer")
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
end
