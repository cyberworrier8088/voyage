# frozen_string_literal: true

require "application_system_test_case"

module ReviewSummaryPage
  extend ActiveSupport::Concern

  included do
    setup do
      @project = create_shipped_project(hackatime_names: %w[alpha])
      record_ship_hours(@project, seconds: 12 * 3600, ai_seconds: 3 * 3600)
      @project.update_columns(fraud_project_id: "joe-1")
      @project.user.update!(name: "Wren", slack_id: "U0DEADBEEF", verification_status: "verified",
                            hackatime_user_id: "4242")
      sign_in_as create_user(admin: true)
    end
  end

  def horizontal_overflow
    page.evaluate_script("document.documentElement.scrollWidth - document.documentElement.clientWidth")
  end
end

class ReviewSummaryLayoutTest < ApplicationSystemTestCase
  include ReviewSummaryPage

  def resize_inner(width, height)
    page.current_window.resize_to(width, height)
    chrome = page.evaluate_script("window.outerWidth - window.innerWidth")
    page.current_window.resize_to(width + chrome, height)
    assert_equal width, page.evaluate_script("window.innerWidth")
  end

  test "the submission card keeps the timeline tabs in the first 600px of a laptop screen" do
    visit review_project_path(@project)
    resize_inner(1440, 900)

    assert_selector ".review-summary__facts button[aria-label='Run checks again']"
    assert_selector ".review-summary__facts a[aria-label='Open fraud review']"
    tabs_top = page.evaluate_script("document.getElementById('pane-tab-timeline').getBoundingClientRect().top")
    assert_operator tabs_top, :<, 600
    screenshot "review-page/summary"

    find(".review-card summary", text: "Telescreen").click
    assert_link "Project ↗", href: /\/projects\/joe-1\z/
    assert_link "Hackatime ↗", href: /workbench\/hackatime\/overview\?.*u=4242/
    screenshot "review-page/summary-telescreen-menu"
    find(".review-card summary", text: "Telescreen").click

    resize_inner(1100, 900)
    assert_equal 0, horizontal_overflow
    screenshot "review-page/summary-1100"
  end
end

class ReviewSummaryMobileTest < ApplicationSystemTestCase
  include ReviewSummaryPage

  # Firefox won't shrink a window below 500px, so phones are emulated in Chrome.
  driven_by :selenium, using: :headless_chrome, options: { name: :mobile_chrome } do |options|
    options.add_emulation(device_metrics: { width: MobileViewport::WIDTH, height: MobileViewport::HEIGHT,
                                            pixelRatio: 2, touch: true, mobile: true })
  end

  test "the submission card stacks on a phone without scrolling sideways" do
    visit review_project_path(@project)

    assert_equal 0, horizontal_overflow
    image, about, facts = page.evaluate_script(<<~JS)
      [".review-summary__body > div:first-child", ".review-summary__about", ".review-summary__facts"]
        .map((s) => document.querySelector(s).getBoundingClientRect().top)
    JS
    assert_operator image, :<, about
    assert_operator about, :<, facts
    page.execute_script("document.querySelector('.review-summary__facts').scrollIntoView({ block: 'center' })")
    screenshot "review-page/summary-390"

    find(".review-card summary", text: "Telescreen").click
    left, right = page.evaluate_script(<<~JS)
      (({ left, right }) => [left, right])(document.querySelector(".review-card details[open] .plate").getBoundingClientRect())
    JS
    assert_operator left, :>=, 0
    assert_operator right, :<=, MobileViewport::WIDTH
    screenshot "review-page/summary-390-telescreen-menu"
  end
end
