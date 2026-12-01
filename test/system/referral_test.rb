# frozen_string_literal: true

require "application_system_test_case"

class ReferralSystemTest < ApplicationSystemTestCase
  test "a referral link opens a dismissable modal on the landing page" do
    create_user(username: "bramric")
    create_user(username: "quirrel")

    page.driver.browser.manage.window.resize_to(1440, 900)
    visit root_path(ref: "bramric")

    within("dialog#referral[open]") do
      assert_text "@bramric wants you to join them on #{Keep::NAME}!"
      assert_button "Join @bramric and 1 other voyager"
    end
    screenshot "referral-modal"

    page.driver.browser.manage.window.resize_to(MobileViewport::WIDTH, MobileViewport::HEIGHT)
    screenshot "referral-modal-mobile"

    click_on "Close"
    assert_no_selector "dialog#referral[open]"
    assert_selector ".landing-home header"
  end

  test "the owner's profile shows their referral link" do
    owner = create_user(username: "bramric")
    sign_in_as(owner)
    visit profile_path("bramric")

    within("[data-testid=referral-link]") do
      assert_text root_url(ref: "bramric", host: Capybara.current_session.server.host,
                           port: Capybara.current_session.server.port)
    end
    screenshot "referral-profile"

    create_user(referrer: owner)
    visit settings_path
    assert_selector "[data-testid=referral-count]", text: "1 person"
    screenshot "referral-settings"
  end
end
