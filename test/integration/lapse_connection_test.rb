# frozen_string_literal: true

require "test_helper"

class LapseConnectionTest < ActionDispatch::IntegrationTest
  test "connecting Lapse stores the token and handle against the signed-in user" do
    user = create_user
    sign_in_as(user)

    OmniAuth.config.mock_auth[:lapse] = lapse_auth_hash(uid: "lp_77", token: "lp_live", handle: "mapmaker")
    get "/auth/lapse/callback"

    assert_response :success
    assert_select "h3", text: "Lapse connected"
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

  test "the status endpoint answers with one boolean" do
    sign_in_as(create_user)
    get lapse_status_path

    assert_response :success
    assert_equal({ "connected" => false }, response.parsed_body)
  end

  test "the new project form asks for Lapse next to Hackatime, and stops once it is linked" do
    user = create_user
    sign_in_as(user)
    get new_project_path(idea: "yes")

    assert_select "turbo-frame#lapse_link .lapse-connect", text: "Connect Lapse"
    assert_select "form#lapse_connect[action=?][target=_blank]", auth_request_path(provider: "lapse")
    assert_select "turbo-frame#lapse_link", text: /recommended if you are building hardware/

    user.update!(lapse_user_id: "lp_9", lapse_handle: "mapmaker", lapse_access_token: "lp_live",
                 lapse_token_expires_at: 30.days.from_now)
    get new_project_path(idea: "yes")

    assert_select ".lapse-connect", count: 0
    assert_select "form#lapse_connect", count: 0
    assert_select "turbo-frame#lapse_link", text: /Connected as @mapmaker/

    get lapse_link_path
    assert_select "turbo-frame#lapse_link", text: /Connected as @mapmaker/
  end

  test "settings offer connect or disconnect, and the profile panel shows the handle to the owner" do
    user = create_veteran(name: "Cornifer", email: "cornifer@example.com", username: "cornifer")
    user.update!(hackatime_user_id: "u-42", hackatime_access_token: "tok", hackatime_token_expires_at: 1.day.from_now)
    sign_in_as(user)

    get profile_settings_path
    assert_select "form[action=?]", auth_request_path(provider: "lapse")
    get profile_path("cornifer")
    assert_select "dd", text: /Not linked/

    user.update!(lapse_user_id: "lp_9", lapse_handle: "mapmaker", lapse_access_token: "lp_live",
                 lapse_token_expires_at: 30.days.from_now)
    get profile_settings_path
    assert_select "form[action=?] button", lapse_connection_path, text: "Disconnect"
    assert_select "dd", text: "@mapmaker"
    get profile_path("cornifer")
    assert_select "dd", text: /@mapmaker/
  end
end
