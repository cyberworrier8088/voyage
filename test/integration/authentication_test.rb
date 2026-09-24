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

  test "the configured scopes always carry the default ones" do
    assert_equal [], HACK_CLUB_OIDC_DEFAULT_SCOPES.map(&:to_sym) - HACK_CLUB_OIDC_SCOPES
  end

  test "a scope is asked for once however often it is listed" do
    assert_equal HACK_CLUB_OIDC_SCOPES.uniq, HACK_CLUB_OIDC_SCOPES
  end

  test "the last screen of onboarding collects an email and hands it to the provider as a login hint" do
    patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }
    post accept_onboarding_path(step: "first_project")
    patch onboarding_path(step: "first_project"), params: { user: { username: "bramwyn" } }
    get onboarding_path(step: "first_project")

    assert_select "form[action=?][data-turbo=?]",
                  auth_request_path(provider: "hack_club"), "false" do
      assert_select "input[type=email][name=?][required]", "login_hint"
    end
    assert_select "input[name=login_hint][aria-label]"
  end

  test "every sign-in button opts out of Turbo so the provider redirect is followed" do
    get root_path
    assert_select "form[action=?][data-turbo=?]",
                  auth_request_path(provider: "hack_club"), "false"

    sign_in_as(create_user)
    get profile_settings_path
    assert_select "form[action=?][data-turbo=?]",
                  auth_request_path(provider: "hackatime"), "false"
  end

  test "the reset button is nowhere to be found outside development" do
    assert_not Rails.application.routes.url_helpers.respond_to?(:dev_reset_path),
               "the reset route is drawn in #{Rails.env}"

    sign_in_as(create_user)
    get projects_path

    assert_select "div[role=dialog][aria-label=?]", "Settings" do
      assert_select "form", count: 0
      assert_select "*", text: /Reset the database/, count: 0
    end
  end

  test "a flash renders as a dismissable notification rather than inline" do
    sign_in_as(create_user, name: "Hornet")

    assert_select "main .toast", count: 0
    assert_select ".toast-stack .toast", text: /Welcome/
    assert_select ".toast button[aria-label=?]", "Dismiss notification"
  end

  test "no page reaches out to another host for an asset" do
    get root_path

    assert_select "link[href^=?]", "http", count: 0
    assert_select "script[src^=?]", "http", count: 0

    css = Rails.application.assets.load_path.find("tailwind.css").content.gsub(%r{/\*.*?\*/}m, "")

    assert_no_match %r{@import\s+(url\()?["']?https?://}, css
    assert_no_match %r{url\(["']?https?://}, css
  end

  test "the sidebar keeps the role-locked destinations behind a line of their own" do
    sign_in_as(create_user(role: :admin))
    get projects_path

    assert_select ".sidebar nav[aria-label=?]", "Main" do
      assert_select "a[href=?]", projects_path
      assert_select "a[href=?]", admin_root_path, count: 0
    end
    assert_select ".sidebar nav[aria-label=?]", "Staff" do
      assert_select "a[href=?]", admin_root_path
      assert_select "a[href=?]", review_root_path, count: 0
    end
  end

  test "onboarding drops the sidebar but keeps the corners" do
    sign_in_as(create_user(onboarding_step: 0))
    get onboarding_path(Onboarding::FIRST_STEP)

    assert_select ".sidebar", count: 0
    assert_select ".menu-bar button[aria-label=?]", "Settings"
    assert_select ".menu-bar form[action=?] button[aria-label=?]", sign_out_path, "Sign out"
  end

  test "signing in creates a user and starts them on onboarding" do
    OmniAuth.config.mock_auth[:hack_club] = hack_club_auth_hash(
      uid: "ident!newcomer", email: "new@example.com", name: "Newcomer", slack_id: "U9"
    )

    assert_difference "User.count", 1 do
      get "/auth/hack_club/callback"
    end

    assert_redirected_to onboarding_path(step: "character")
    user = User.find_by(hca_id: "ident!newcomer")

    assert_equal "U9", user.slack_id
    assert_not user.onboarded?

    follow_redirect!

    assert_response :success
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

  test "the landing page's one control becomes a link once you are signed in" do
    sign_in_as(create_user)
    get root_path

    assert_response :success
    assert_select "section.landing-hero"
    assert_select "a[href=?]", overview_path, text: /Start/
    assert_select "form[action=?]", auth_request_path(provider: "hack_club"), count: 0
    assert_select "input[name=?]", "login_hint", count: 0
  end

  test "connecting Hackatime stores the token against the signed-in user" do
    user = create_user
    sign_in_as(user)

    OmniAuth.config.mock_auth[:hackatime] = hackatime_auth_hash(uid: "77", token: "ht_live")
    get "/auth/hackatime/callback"

    assert_response :success
    assert_select "h3", text: "Hackatime connected"
    assert_select ".sidebar a", count: 0
    user.reload

    assert_equal "77", user.hackatime_user_id
    assert_equal "ht_live", user.hackatime_access_token
    assert user.hackatime_connected?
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
