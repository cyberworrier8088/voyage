# frozen_string_literal: true

require "test_helper"

class FollowsTest < ActionDispatch::IntegrationTest
  setup do
    @followed = create_user(username: "bramric")
    @visitor = create_user(username: "cornifer")
  end

  test "signed-out visitors are sent to sign in" do
    post follows_path, params: { followable_type: "User", followable_id: @followed.id }
    assert_redirected_to root_path
  end

  test "following and unfollowing a user" do
    sign_in_as @visitor

    post follows_path, params: { followable_type: "User", followable_id: @followed.id }
    follow = @visitor.follows.sole
    assert_equal @followed, follow.followable

    delete follow_path(follow)
    assert_empty @visitor.follows.reload
  end

  test "an unknown followable type 404s" do
    sign_in_as @visitor

    post follows_path, params: { followable_type: "Devlog", followable_id: 1 }
    assert_response :not_found
  end

  test "a hidden profile 404s rather than confirming it exists" do
    sign_in_as @visitor
    hidden = create_user(profile_public: false, username: "quietone")

    post follows_path, params: { followable_type: "User", followable_id: hidden.id }
    assert_response :not_found
  end

  test "you cannot unfollow with somebody else's follow id" do
    sign_in_as @visitor
    other = create_user(username: "maplebrook")
    follow = Follow.create!(follower: other, followable: @followed)

    delete follow_path(follow)
    assert_response :not_found
    assert follow.reload.persisted?
  end
end
