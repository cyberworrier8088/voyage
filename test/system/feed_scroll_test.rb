# frozen_string_literal: true

require "application_system_test_case"

class FeedScrollTest < ApplicationSystemTestCase
  setup do
    @viewer = create_user(username: "cornifer")
    @logs = 25.times.map do |i|
      project = create_project(user: create_user(username: "maker#{i}"), title: "Project #{i}")
      devlog = create_devlog(project, body: "Devlog number #{i}: wired the ledger up and fixed the streak count.")
      devlog.update_columns(created_at: (i + 1).minutes.ago)
      devlog
    end
    sign_in_as(@viewer)
    page.execute_script("localStorage.setItem('keep:transitions', 'off')")
  end

  test "scrolling to the bottom loads the next devlogs, and liking one keeps the scroll" do
    visit feed_path
    assert_selector ".feed-card", count: 20

    page.execute_script("window.scrollTo(0, document.body.scrollHeight)")
    assert_selector ".feed-card", count: 25
    assert_selector ".feed-end"

    last = @logs.last
    within("##{dom_id(last, :feed)}") { click_on "Like" }
    within("##{dom_id(last, :feed)}") { assert_button "Liked · 1" }
    assert_selector ".feed-card", count: 25

    screenshot("feed-scrolled")
  end
end
