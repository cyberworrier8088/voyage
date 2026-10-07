# frozen_string_literal: true

require "test_helper"

class OnboardingStartTest < ActionDispatch::IntegrationTest
  test "the landing page asks a stranger for an email and keeps it for the sign-in step" do
    get root_path
    assert_select "form[action='#{start_onboarding_path}'] input[type=email][required]"

    post start_onboarding_path, params: { email: "bram@example.com" }
    assert_redirected_to onboarding_path(step: Onboarding::FIRST_STEP)

    patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }
    post accept_onboarding_path(step: Onboarding::LAST_STEP)
    patch onboarding_path(step: Onboarding::LAST_STEP), params: { user: { username: "bramwyn" } }
    get onboarding_path(step: Onboarding::LAST_STEP)
    assert_select "input[name=login_hint][value='bram@example.com']"
  end

  test "signing in with Hack Club Auth from the landing page runs onboarding without the sign-in step" do
    get root_path
    assert_select "form[action='#{auth_request_path(provider: 'hack_club')}']", minimum: 1

    OmniAuth.config.mock_auth[:hack_club] =
      hack_club_auth_hash(uid: "ident!stranger", email: "stranger@example.com", name: "A Stranger")
    get "/auth/hack_club/callback"
    assert_redirected_to onboarding_path(step: "character")

    patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }
    assert_redirected_to onboarding_path(step: Onboarding::LAST_STEP)

    post accept_onboarding_path(step: Onboarding::LAST_STEP)
    get onboarding_path(step: Onboarding::LAST_STEP)
    assert_select "input[name=?]", "user[username]"

    patch onboarding_path(step: Onboarding::LAST_STEP), params: { user: { username: "bramwyn" } }
    get onboarding_path(step: Onboarding::LAST_STEP)
    assert_select "input[name=login_hint]", count: 0
    assert_select "form[action=?]", finish_onboarding_path(step: Onboarding::LAST_STEP)
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/onboarding-signed-in-first-quest.html"), response.body)

    post finish_onboarding_path(step: Onboarding::LAST_STEP)
    assert_redirected_to new_project_path
    assert_predicate User.find_by(hca_id: "ident!stranger"), :onboarded?
  end

  test "an empty or broken email sends them back to the landing page" do
    post start_onboarding_path, params: { email: "not-an-email" }
    assert_redirected_to root_path
    assert_equal "Add your email to start.", flash[:alert]
  end
end
