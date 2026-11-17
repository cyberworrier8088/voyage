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
    assert_selector "#landing-tray-headwear .landing-maker__reward[aria-pressed='true'][title='An accessory exclusive to RSVPs'] .landing-maker__badge"
    find("#landing-tray-headwear button[data-value='2']").click
    assert_no_selector ".landing-maker__slot--reward .landing-maker__badge"
    screenshot("rsvp-maker")

    fill_in "email", with: "orpheus@example.com"
    click_link "Download image"
    url = CGI.unescape(find(".landing-maker__download")["href"])
    assert_includes url, "/rsvp/avatar?"
    assert_includes url, "avatar[headwear]=2"
    assert_not_includes url, "orpheus"

    find(".avatar-edit__button").click
    within("dialog[open]") do
      click_link "Download image"
      assert_includes CGI.unescape(find_link("Download image")["href"]), "avatar[headwear]=2"
      screenshot("rsvp-editor")
      click_button "Done"
    end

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
