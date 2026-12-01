# frozen_string_literal: true

require "test_helper"

class LapseConnectionTest < ActionDispatch::IntegrationTest
  test "connecting Lapse stores the token and handle against the signed-in user" do
    user = create_user
    sign_in_as(user)

    OmniAuth.config.mock_auth[:lapse] = lapse_auth_hash(uid: "lp_77", token: "lp_live", handle: "mapmaker")
    get "/auth/lapse/callback"

    assert_response :success
    assert_select "h2", text: "Lapse connected"
    user.reload

    assert_equal "lp_77", user.lapse_user_id
    assert_equal "mapmaker", user.lapse_handle
    assert_equal "lp_live", user.lapse_access_token
    assert user.lapse_connected?
    assert_in_delta 30.days.from_now, user.lapse_token_expires_at, 60
  end

  test "the callback does nothing for a signed-out visitor" do
    OmniAuth.config.mock_auth[:lapse] = lapse_auth_hash

    get "/auth/lapse/callback"

    assert_response :redirect
    assert_nil User.find_by(lapse_user_id: "lp_9")
  end

  test "an expired token counts as not connected, and disconnecting clears it" do
    user = create_user(lapse_user_id: "lp_9", lapse_handle: "old", lapse_access_token: "lp_old",
                       lapse_token_expires_at: 1.minute.ago)
    sign_in_as(user)

    assert_not user.lapse_connected?

    user.update!(lapse_token_expires_at: 1.day.from_now)
    assert user.lapse_connected?

    delete lapse_connection_path
    assert_redirected_to profile_settings_path
    assert_not user.reload.lapse_connected?
    assert_nil user.lapse_access_token
    assert_equal "lp_9", user.lapse_user_id
  end
end
