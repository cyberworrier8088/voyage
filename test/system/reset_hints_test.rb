# frozen_string_literal: true

require "application_system_test_case"

class ResetHintsTest < ApplicationSystemTestCase
  TIME_LEFT = /Resets in (\d+d \d+h|\d+h \d+m|\d+m)/

  setup do
    @maker = create_veteran(name: "Cornifer", email: "cornifer@example.com", time_zone: "America/Los_Angeles")
    create_project(user: @maker)
    sign_in_as(@maker)
  end

  test "the streak and weekly quest hints show the time left in the member's UTC offset" do
    visit overview_path(book: "home")

    find("#home-book-page-home .home-row--streak .hint__button").hover
    assert_selector "#hint-streak-reset", text: /#{TIME_LEFT} \(UTC-[78]\)/, visible: :visible
    screenshot "reset-hint-streak"

    click_on "Weekly"
    find("#home-book-page-weekly .quests__head .hint__button").hover
    assert_selector "#home-book-page-weekly #hint-weekly-reset", text: /#{TIME_LEFT} \(UTC-[78]\)/, visible: :visible
    screenshot "reset-hint-weekly"
  end

  test "the circuit hint shows the time left in UTC" do
    visit circuit_path

    find(".circuit-page__bar .hint__button").hover
    assert_selector "#hint-circuit", text: /#{TIME_LEFT} \(UTC\)/, visible: :visible
    screenshot "reset-hint-circuit"
  end
end
