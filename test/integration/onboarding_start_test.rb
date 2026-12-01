# frozen_string_literal: true

require "test_helper"

class OnboardingStartTest < ActionDispatch::IntegrationTest
  test "signing in with Hack Club Auth from the landing page runs onboarding without the sign-in step" do
    get root_path
    assert_select "form[action='#{auth_request_path(provider: 'hack_club')}']", minimum: 1

    OmniAuth.config.mock_auth[:hack_club] =
      hack_club_auth_hash(uid: "ident!stranger", email: "stranger@example.com", name: "A Stranger")
    get "/auth/hack_club/callback"
    assert_redirected_to onboarding_path(step: "character")

    get onboarding_path(step: "character")
    assert_select "input[name=?]", "user[username]"
    patch onboarding_path(step: "character"), params: { user: { username: "bramwyn" } }
    assert_redirected_to onboarding_path(step: "character")

    patch onboarding_path(step: "character"), params: { user: { experience_level: "experienced" } }
    assert_redirected_to onboarding_path(step: Onboarding::LAST_STEP)

    post accept_onboarding_path(step: Onboarding::LAST_STEP)
    get onboarding_path(step: Onboarding::LAST_STEP)
    assert_select "input[name=login_hint]", count: 0
    assert_select "form[action=?]", finish_onboarding_path(step: Onboarding::LAST_STEP)
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/onboarding-signed-in-first-quest.html"), response.body)

    post finish_onboarding_path(step: Onboarding::LAST_STEP)
    assert_redirected_to new_project_path
    assert_predicate User.find_by(hca_id: "ident!stranger"), :onboarded?
  end
end
