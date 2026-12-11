# frozen_string_literal: true

require "application_system_test_case"

class FeedLayoutTest < ApplicationSystemTestCase
  OVERLAP_JS = <<~JS
    (() => {
      const boxes = [...document.querySelectorAll(".feed-card")].map((card) => card.getBoundingClientRect())
      return boxes.some((a, i) => boxes.some((b, j) => i < j && a.left < b.right - 1 && b.left < a.right - 1 &&
                                                       a.top < b.bottom - 1 && b.top < a.bottom - 1))
    })()
  JS
  POSITIONS_JS = <<~JS
    [...document.querySelectorAll(".feed-card")].slice(0, 20)
      .map((card) => { const box = card.getBoundingClientRect(); return [Math.round(box.left + scrollX), Math.round(box.top + scrollY)] })
  JS

  setup do
    sign_in_as create_user(username: "cornifer")
    page.execute_script("localStorage.setItem('keep:transitions', 'off')")
    25.times do |i|
      project = create_project(user: create_user(username: "maker#{i}"), title: "Project #{i}")
      devlog = create_devlog(project, body: "Wired the ledger up and fixed the streak count. " * (1 + (i % 4) * 3))
      devlog.update_columns(created_at: (i + 1).minutes.ago)
      devlog.media.attach(screenshot_upload).then { devlog.media.sole.blob.analyze } if (i % 3).zero?
      member = create_user(username: "fan#{i}")
      member.like!(devlog) if i < 6
    end
  end

  def theme(name) = page.execute_script("document.cookie = 'theme=#{name}; path=/'")

  def packed_without_overlap?
    eventually do
      page.evaluate_script("[...document.querySelectorAll('.feed-card')].every((card) => card.style.gridRowEnd)") &&
        !page.evaluate_script(OVERLAP_JS)
    end
  end

  test "gallery is kept on reload, and loading the next page moves no card above it" do
    page.current_window.resize_to(1440, 1100)
    visit feed_path
    assert_selector ".feed-columns .feed-list--list .feed-card", count: 20
    assert_selector ".feed-aside", text: "Top devlogs this week"
    %w[light dark].each do |name|
      theme(name)
      visit feed_path
      screenshot "feed/feed-list-1440-#{name}"
    end

    click_on "Gallery"
    assert_selector ".feed-list.is-packed .feed-card", count: 20
    visit feed_path
    assert_selector ".feed-list.is-packed .feed-card", count: 20
    assert_selector ".view-switch a[aria-current=true][aria-label=Gallery]"
    assert_no_selector ".feed-aside"
    assert packed_without_overlap?, "feed cards overlap"
    settle_the_screen
    assert_equal 2, page.evaluate_script(POSITIONS_JS).map(&:first).uniq.size
    screenshot "feed/feed-gallery-1440-dark"

    before = page.evaluate_script(POSITIONS_JS)
    eventually { scroll_to(:bottom) && page.has_selector?(".feed-card", count: 25, wait: 0.5) }
    assert_selector ".feed-card", count: 25
    assert packed_without_overlap?, "feed cards overlap after the next page"
    settle_the_screen
    assert_equal before, page.evaluate_script(POSITIONS_JS)

    theme("light")
    visit feed_path
    assert_selector ".feed-list.is-packed .feed-card", count: 20
    screenshot "feed/feed-gallery-1440-light"
  end
end
