# frozen_string_literal: true

require "application_system_test_case"

class SettingsProfileTest < ApplicationSystemTestCase
  setup do
    @member = create_user(username: "hornet", tagline: "Needle in hand.")
    sign_in_as @member
  end

  test "the public profile preview follows the profile form before saving" do
    visit settings_path(tab: "profile")
    preview = find("[data-profile-preview-target=card]")
    assert_selector "[data-profile-preview-target=tagline]", text: "Needle in hand."

    fill_in "Tagline", with: "Gone to Deepnest."
    fill_in "About you", with: "I map caverns."
    find(".card-swatch[title='#{User::CARD_COLORS["grape"]}']").click

    assert_selector "[data-profile-preview-target=tagline]", text: "Gone to Deepnest."
    assert_selector "[data-profile-preview-target=bio]", text: "I map caverns."
    assert_includes preview[:class], "profile-card--grape"

    fill_in "Tagline", with: ""
    assert_no_selector "[data-profile-preview-target=tagline]"
    assert_nil @member.reload.bio
  end

  test "the profile tab renders at desktop and phone widths in both themes" do
    %w[light dark].each do |theme|
      visit settings_path(tab: "preferences")
      within("main") { choose theme.capitalize, allow_label_click: true }

      [ [ 1440, 1100 ], [ 390, 844 ] ].each do |width, height|
        page.current_window.resize_to(width, height)
        visit settings_path(tab: "profile")
        assert_selector "h2", text: "Connections"
        screenshot "settings-profile/#{theme}-#{width}"
        page.execute_script("window.scrollTo(0, document.body.scrollHeight)")
        screenshot "settings-profile/#{theme}-#{width}-bottom"
      end
    end
  ensure
    page.current_window.resize_to(1400, 1100)
  end
end
