# frozen_string_literal: true

require "application_system_test_case"

class RsvpPageTest < ApplicationSystemTestCase
  setup { Setting.current.update!(launch_stage: "rsvp") }

  test "a visitor arrives wearing the cone, swaps hats and RSVPs with their avatar" do
    visit root_path
    assert_selector ".landing-maker__slot--reward .landing-maker__badge"
    assert_no_selector "#landing-tray-headwear"
    screenshot("rsvp-hero")

    find(".landing-maker__slot--reward").click
    assert_selector "#landing-tray-headwear .landing-maker__reward[aria-pressed='true'] .landing-maker__badge"
    find("#landing-tray-headwear button[data-value='2']").click
    assert_no_selector ".landing-maker__slot--reward .landing-maker__badge"
    screenshot("rsvp-maker")

    fill_in "email", with: "orpheus@example.com"
    click_button "RSVP"

    assert_selector ".landing-rsvp__done", text: "You're on the list."
    assert_equal "2", Rsvp.sole.avatar_parts["headwear"]
    screenshot("rsvp-done")
  end

  test "the RSVP form fits a phone screen" do
    page.current_window.resize_to(MobileViewport::WIDTH, MobileViewport::HEIGHT)
    visit root_path

    ticket = find(".landing-maker__ticket")
    assert_operator ticket.rect.y + ticket.rect.height, :<=, MobileViewport::HEIGHT
    screenshot("rsvp-hero-phone")
  end
end
