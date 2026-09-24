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

  test "an empty or broken email sends them back to the landing page" do
    post start_onboarding_path, params: { email: "not-an-email" }
    assert_redirected_to root_path
    assert_equal "Add your email to start.", flash[:alert]
  end

  test "a signed-in person gets a plain start button and no email box" do
    sign_in_as(create_user)
    get root_path
    assert_select "input[type=email]", count: 0
    assert_select "a.key", text: "Start"
  end
end
