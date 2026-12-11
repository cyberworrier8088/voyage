# frozen_string_literal: true

require "test_helper"

class AuthenticationTest < ActionDispatch::IntegrationTest
  test "we ask Hack Club Auth only for scopes this client is registered for" do
    assert_equal %w[openid email verification_status], HACK_CLUB_OIDC_DEFAULT_SCOPES

    [ "profile", "slack_id" ].each do |unregistered|
      assert_not_includes HACK_CLUB_OIDC_DEFAULT_SCOPES, unregistered,
                          "#{unregistered} is not registered for this client and takes sign-in down with it"
    end

    assert_not_includes HACK_CLUB_OIDC_DEFAULT_SCOPES, "name"

    [ "phone", "birthdate", "address" ].each do |absent|
      assert_not_includes HACK_CLUB_OIDC_DEFAULT_SCOPES, absent
    end
  end

  test "the session cookie outlives the browser for as long as the server keeps the session" do
    sign_in_as(create_user)

    cookie = Array(response.headers["Set-Cookie"]).join("\n").lines.find { |line| line.start_with?("_v2_session=") }
    assert cookie, "no _v2_session cookie was set"
    expires = Time.httpdate(cookie[/expires=([^;]+)/i, 1])
    assert_in_delta User::SESSION_LIFETIME.from_now.to_i, expires.to_i, 60
  end

  test "every sign-in button opts out of Turbo so the provider redirect is followed" do
    get root_path
    assert_select "form[action=?][data-turbo=?]",
                  auth_request_path(provider: "hack_club"), "false"

    sign_in_as(create_user)
    get settings_path(tab: "profile")
    assert_select "form[action=?][data-turbo=?]",
                  auth_request_path(provider: "hackatime", back: 1), "false"
  end

  test "the reset button is nowhere to be found outside development" do
    assert_not Rails.application.routes.url_helpers.respond_to?(:dev_reset_path),
               "the reset route is drawn in #{Rails.env}"

    sign_in_as(create_user)
    get projects_path

    assert_select "div[role=dialog][aria-label=?]", "Settings" do
      assert_select "form", count: 1
      assert_select "form[action=?]", sign_out_path
      assert_select "*", text: /Reset the database/, count: 0
    end
  end

  test "no page reaches out to another host for an asset" do
    get root_path

    assert_select "link[href^=?]", "http", count: 0
    assert_select "script[src^=?]", "http", count: 0

    css = Rails.application.assets.load_path.find("tailwind.css").content.gsub(%r{/\*.*?\*/}m, "")

    assert_no_match %r{@import\s+(url\()?["']?https?://}, css
    assert_no_match %r{url\(["']?https?://}, css
  end

  test "signing in an established participant lands on the overview" do
    user = create_user(hca_id: "ident!established")
    OmniAuth.config.mock_auth[:hack_club] = hack_club_auth_hash(uid: user.hca_id)

    get "/auth/hack_club/callback"

    assert_redirected_to overview_path
  end

  test "a visitor bounced off a deep link is returned to it after signing in" do
    user = create_user
    get new_project_path

    assert_redirected_to root_path

    OmniAuth.config.mock_auth[:hack_club] = hack_club_auth_hash(uid: user.hca_id)
    get "/auth/hack_club/callback"

    assert_redirected_to new_project_path
  end

  test "signing out clears the session" do
    sign_in_as(create_user)
    get projects_path

    assert_response :success

    delete sign_out_path

    assert_redirected_to root_path

    get projects_path

    assert_redirected_to root_path
  end

  test "connecting Hackatime stores the token against the signed-in user" do
    user = create_user
    sign_in_as(user)

    OmniAuth.config.mock_auth[:hackatime] = hackatime_auth_hash(uid: "77", token: "ht_live")
    get "/auth/hackatime/callback"

    assert_response :success
    assert_select "h2", text: "Hackatime connected"
    assert_select ".dock a", count: 0
    user.reload

    assert_equal "77", user.hackatime_user_id
    assert_equal "ht_live", user.hackatime_access_token
    assert user.hackatime_connected?
    first_linked = user.hackatime_connected_at
    assert first_linked

    travel 1.day do
      get "/auth/hackatime/callback"
      assert_equal first_linked, user.reload.hackatime_connected_at
    end
  end

  test "disconnecting Hackatime clears the token" do
    user = connected_user
    sign_in_as(user)

    delete hackatime_connection_path

    assert_not user.reload.hackatime_connected?
  end

  test "the Hackatime callback does nothing for a signed-out visitor" do
    OmniAuth.config.mock_auth[:hackatime] = hackatime_auth_hash

    get "/auth/hackatime/callback"

    assert_redirected_to root_path
  end
end
