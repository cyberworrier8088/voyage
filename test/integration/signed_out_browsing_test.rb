# frozen_string_literal: true

require "test_helper"

class SignedOutBrowsingTest < ActionDispatch::IntegrationTest
  setup do
    @campaign = create_published_campaign(region_id: 1)
  end

  test "a signed-out pot of gold claim is refused with a sign-up message" do
    post rainbow_claim_path

    assert_redirected_to overview_path
    assert_equal "Sign up to collect the pot of gold.", flash[:alert]
  end

  test "a region page still needs a sign-in" do
    get map_region_path(1)

    assert_redirected_to root_path
  end

  test "the feed reads without follow buttons or the for-you tab" do
    author = create_user(username: "sprout")
    project = create_project(user: author)
    create_devlog(project)

    get feed_path

    assert_response :success
    assert_select ".feed-card", minimum: 1
    assert_select "form[action=?]", follows_path, count: 0
    assert_select "a[href=?]", for_you_feed_path, count: 0

    get for_you_feed_path
    assert_redirected_to root_path
  end
end
