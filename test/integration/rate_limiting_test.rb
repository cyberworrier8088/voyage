# frozen_string_literal: true

require "test_helper"

class RateLimitingTest < ActionDispatch::IntegrationTest
  test "a public profile stops answering a name-guessing flood" do
    121.times { get profile_path("nobody-here") }

    assert_response :too_many_requests
  end

  test "sign-in stops answering a flood, in words" do
    61.times { post "/auth/hack_club/callback" }

    assert_redirected_to root_path
    assert_match(/too many sign-in attempts/i, flash[:alert])
  end

  test "the admin list stops answering a flood" do
    sign_in_as create_user(admin: true, email: "quirrel@example.com")

    121.times { get admin_users_path }

    assert_response :too_many_requests
  end
end
