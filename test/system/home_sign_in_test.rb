# frozen_string_literal: true

require "application_system_test_case"

class HomeSignInTest < ApplicationSystemTestCase
  test "the landing page offers Hack Club Auth sign-in beside the email form" do
    visit root_path

    within(".landing-hero") do
      assert_selector "form[action='#{start_onboarding_path}'] input[type=email]"
      assert_button "Sign in with Hack Club Auth"
    end
    screenshot "home-sign-in"

    page.driver.browser.manage.window.resize_to(MobileViewport::WIDTH, MobileViewport::HEIGHT)
    screenshot "home-sign-in-mobile"
  end
end
