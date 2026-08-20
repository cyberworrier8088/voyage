# frozen_string_literal: true

require "test_helper"

# The ceilings on the routes a stranger can reach.
#
# Each one is asserted rather than assumed, because a rate limit that silently
# stopped counting looks exactly like a rate limit nobody has reached: the store
# these count in exists for that reason. See
# config/initializers/rate_limiting.rb.
class RateLimitingTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(name: "Cornifer", email: "cornifer@example.com", username: "cornifer",
                        character_name: "Cornifer", profile_public: true)
  end

  test "a public profile stops answering a name-guessing flood" do
    121.times { get profile_path("nobody-here") }

    assert_response :too_many_requests
  end

  # The limit is on the route and not on the name, so the flood does not become
  # allowed again by aiming it at a profile that exists.
  test "the flood is over even for a name that is real" do
    121.times { get profile_path("nobody-here") }
    get profile_path("cornifer")

    assert_response :too_many_requests
  end

  test "a share card stops answering a flood" do
    121.times { get profile_card_path("nobody-here", digest: "x") }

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

  # A limit that outlived the request it was counting would take the app down
  # with it, so the counters are asserted to be per test.
  test "each test starts with the counters clear" do
    get profile_path("cornifer")

    assert_response :success
  end
end
