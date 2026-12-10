# frozen_string_literal: true

require "application_system_test_case"

class NoticePreferencesTest < ApplicationSystemTestCase
  test "every message category has a switch, and the required ones can't be turned off" do
    member = create_user(muted_notices: %w[streak])
    sign_in_as member
    visit settings_path(tab: "preferences")

    within "#settings-panel-preferences" do
      Notice::CATALOGUE.each { |category| assert_field "notice-#{category.key}", disabled: :all }
      assert_selector "input.switch:disabled:checked", count: Notice::CATALOGUE.count - Notice::OPTIONAL.count
      assert_unchecked_field "notice-streak"
      assert_field "Campaigns", disabled: true, checked: true
      Notification::MUTABLE_KINDS.each_key { |kind| assert_checked_field "notification-kind-#{kind}" }
    end
    screenshot "notice-preferences/desktop"

    page.current_window.resize_to(500, 900)
    screenshot "notice-preferences/narrow"

    check "notice-streak"
    uncheck "Reminders"
    find_field("notice-streak").ancestor("form").click_button "Save"

    assert_text "Saved."
    assert_equal %w[reminder], member.reload.muted_notices
  end
end
