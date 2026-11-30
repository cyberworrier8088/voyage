# frozen_string_literal: true

require "application_system_test_case"

class NoticePreferencesTest < ApplicationSystemTestCase
  test "every message category has a switch, and the required ones can't be turned off" do
    member = create_user(muted_notices: %w[streak])
    sign_in_as member
    visit settings_path(tab: "preferences")

    within "#settings-panel-preferences" do
      Notice::CATALOGUE.each { |category| assert_field category.name, disabled: :all }
      assert_selector "input.switch:disabled:checked", count: Notice::CATALOGUE.count - Notice::OPTIONAL.count
      assert_unchecked_field "Streaks"
      assert_field "Mentions", disabled: true, checked: true
      assert_field "Campaigns", disabled: true, checked: true
    end
    screenshot "notice-preferences/desktop"

    page.current_window.resize_to(500, 900)
    screenshot "notice-preferences/narrow"

    check "Streaks"
    uncheck "Reminders"
    within("#settings-panel-preferences") { click_button "Save" }

    assert_text "Saved."
    assert_equal %w[reminder], member.reload.muted_notices
  end
end
