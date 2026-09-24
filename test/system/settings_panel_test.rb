# frozen_string_literal: true

require "application_system_test_case"

class SettingsPanelTest < ApplicationSystemTestCase
  setup do
    @maker = create_user(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER")
    create_project(user: @maker, title: "Wayward Compass", hackatime_names: %w[compass])
    sign_in_as(@maker)
  end

  test "groups the settings, hides hints behind info icons, and links sound to its slider" do
    visit overview_path
    find(".menu-bar button[data-panel='settings']").click

    within "[role=dialog][aria-label='Settings']" do
      assert_text "PLAYBACK"
      assert_text "HELP"
      assert_no_text "Button SFX"
      assert_no_link "Your page settings"
      assert_link "Replay the tutorial"
      assert_link "Explain updates again"

      find("button[aria-label='About dialogue typing']").hover
      assert_selector "#hint-typing", text: "one character at a time", visible: true
      screenshot "12-settings-hint-first"

      find("button[aria-label='About sound']").hover
      assert_selector "#hint-sound", text: "Button SFX", visible: true
      screenshot "12-settings-hint"

      find("#setting-sound").click
      assert_equal "0", find("[data-menu-target=volume]", visible: :all).value
      assert_selector "[data-menu-target=volumeLabel]", text: "0%"

      find("#setting-sound").click
      assert_equal "100", find("[data-menu-target=volume]", visible: :all).value
      screenshot "12-settings"
    end
  end
end
