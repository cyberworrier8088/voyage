# frozen_string_literal: true

require "application_system_test_case"

class TourMobileTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, options: { name: :tour_mobile_chrome }

  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  test "on a phone the first quest step leaves its target uncovered and tappable" do
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: MobileViewport::WIDTH, height: MobileViewport::HEIGHT,
                                    deviceScaleFactor: 1, mobile: true)
    create_published_campaign
    sign_in_as create_user(name: "Hornet", tour_seen_at: nil)
    visit overview_path

    2.times do
      find("#tour-title").click
      click_on "Next"
    end
    find("#tour-title").click
    find(".journal-open").click
    find("#tour-title").click
    assert_selector ".tour__card", text: Ui::TourComponent::FIRST_QUEST_STEP[:body]
    assert_no_button "Next"
    settle_the_screen

    target = page.evaluate_script(<<~JS)
      (() => {
        const node = document.querySelector(".quests__task--lit")
        const box = node.getBoundingClientRect()
        const hit = document.elementFromPoint(box.left + box.width / 2, box.top + box.height / 2)
        return node.contains(hit)
      })()
    JS
    screenshot "tour-mobile-first-quest"
    assert target, "the first quest sits under the tour card"

    first(".quests__task--lit").click
    assert_current_path projects_path
  end

  test "on a mid-width screen the journal step leaves Open journal uncovered and tappable" do
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: 720, height: 900, deviceScaleFactor: 1, mobile: true)
    create_published_campaign
    sign_in_as create_user(name: "Quirrel", tour_seen_at: nil)
    visit overview_path

    2.times do
      find("#tour-title").click
      click_on "Next"
    end
    find("#tour-title").click
    assert_selector ".tour__card", text: Ui::TourComponent::HOME_STEPS[2][:body]
    assert_no_button "Next"
    settle_the_screen

    uncovered = page.evaluate_script(<<~JS)
      (() => {
        const node = document.querySelector(".journal-open")
        const box = node.getBoundingClientRect()
        const ring = document.querySelector(".tour__ring").getBoundingClientRect()
        const hit = document.elementFromPoint(box.left + box.width / 2, box.top + box.height / 2)
        return node.contains(hit) && ring.top <= box.top && ring.bottom >= box.bottom
      })()
    JS
    screenshot "tour-mid-width-journal"
    assert uncovered, "Open journal sits under the tour card or outside the ring"

    find(".journal-open").click
    assert_selector ".tour__card", text: Ui::TourComponent::FIRST_QUEST_STEP[:body]
  end

  test "on a phone the last tutorial form step leaves Create project uncovered" do
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: MobileViewport::WIDTH, height: MobileViewport::HEIGHT,
                                    deviceScaleFactor: 1, mobile: true)
    maker = create_user(name: "Tiso", tour_seen_at: nil)
    sign_in_as maker
    visit new_project_path
    fill_in "Title", with: "Practice project"
    fill_in "Description", with: "A page about me."
    2.times do
      find("#tour-title").click
      click_on "Next"
    end
    find("#tour-title").click
    assert_selector ".tour__card", text: Ui::TourComponent::TUTORIAL_FORM_STEPS.last[:body]
    settle_the_screen
    screenshot "tour-mobile-create-project"

    click_on "Create project"
    assert_selector ".tour__card", text: Ui::TourComponent::TUTORIAL_SHOW_STEPS.first[:title]
    assert maker.projects.sole.tutorial?
  end
end
