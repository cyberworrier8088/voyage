# frozen_string_literal: true

require "test_helper"

class OnboardingSkipTest < ActionDispatch::IntegrationTest
  test "a visitor skips the tutorial, signs in, and finishes with the username they picked" do
    post start_onboarding_path, params: { email: "skipper@example.com" }
    follow_redirect!

    assert_select "a.scene-skip[href=?]", onboarding_skip_path
    assert_select ".scene__intro", text: /Sound on/

    get onboarding_skip_path

    assert_select "h1", "Ready to start your voyage?"
    assert_select "a[href=?]", onboarding_path(step: "character"), text: "Back to tutorial"

    patch onboarding_skip_path, params: { user: { username: "skipper" } }

    assert_redirected_to onboarding_skip_path
    follow_redirect!

    assert_select "input[name=login_hint][value=?]", "skipper@example.com"
    assert_match "@skipper", response.body

    OmniAuth.config.mock_auth[:hack_club] = hack_club_auth_hash(uid: "skipper-uid", email: "skipper@example.com",
                                                                name: "Skip Per")
    get "/auth/hack_club/callback"

    assert_redirected_to onboarding_skip_path
    follow_redirect!

    assert_select "input[name='user[username]'][value=?]", "skipper"
    assert_select "button", "Start your voyage"

    patch onboarding_skip_path, params: { user: { username: "skipper" } }

    assert_redirected_to new_project_path
    user = User.find_by!(email: "skipper@example.com")

    assert user.onboarded?
    assert Notification.exists?(user: user, kind: :welcome)
    assert_equal "skipper", user.username
    assert_nil user.experience_level
  end

  test "going back to the tutorial after picking a username keeps the skip link" do
    post start_onboarding_path, params: { email: "waverer@example.com" }
    patch onboarding_skip_path, params: { user: { username: "waverer" } }

    get onboarding_path(step: "character")

    assert_select "a.scene-skip[href=?]", onboarding_skip_path
  end

  test "a signed-in newcomer skips straight to their first project" do
    newcomer = create_newcomer
    sign_in_as(newcomer)

    patch onboarding_skip_path, params: { user: { username: "quickstart" } }

    assert_redirected_to new_project_path
    assert newcomer.reload.onboarded?
    assert_equal "quickstart", newcomer.username
  end

  test "a bad username keeps them on the skip page" do
    patch onboarding_skip_path, params: { user: { username: "" } }

    assert_response :unprocessable_content
    assert_select "h1", "Ready to start your voyage?"
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/onboarding_skip_error.html"), response.body)
  end

  test "an onboarded member is sent home" do
    sign_in_as(create_veteran)
    get onboarding_skip_path

    assert_redirected_to overview_path
  end
end
