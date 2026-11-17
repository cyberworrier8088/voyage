# frozen_string_literal: true

require "application_system_test_case"

class RsvpPageTest < ApplicationSystemTestCase
  setup { Setting.current.update!(launch_stage: "rsvp") }

  test "a visitor tries hats, sees the cone locked and RSVPs from the maker with their avatar" do
    visit root_path
    assert_selector ".landing-rsvp__reward", text: "traffic cone hat"
    screenshot("rsvp-hero")

    find(".landing-divider").scroll_to(:center)
    assert_selector "#landing-tray-headwear .avatar-maker__option--locked[title='RSVP to unlock the cone hat']"
    find("#landing-tray-headwear button[data-value='2']").click
    screenshot("rsvp-maker")

    find(".landing-maker .avatar-edit__button").click
    click_button "Headwear"
    assert find("#avatar-headwear-#{Rsvp.reward_name}", visible: :all).disabled?
    assert_text "RSVP to get the cone hat when Voyage opens."
    screenshot("rsvp-maker-dialog")

    find(".landing-maker__save summary").click
    fill_in "email-maker", with: "orpheus@example.com"
    within(".landing-maker__signup") { click_button "RSVP" }

    assert_selector ".landing-rsvp__done", text: "You're on the list."
    assert_equal "2", Rsvp.sole.avatar_parts["headwear"]
    assert_selector "#landing-tray-headwear button[data-value='2'][aria-pressed='true']"
    screenshot("rsvp-done")
  end

  test "the RSVP form fits a phone screen" do
    page.current_window.resize_to(MobileViewport::WIDTH, MobileViewport::HEIGHT)
    visit root_path

    assert_selector ".landing-rsvp__reward"
    screenshot("rsvp-hero-phone")
  end
end
