# frozen_string_literal: true

require "application_system_test_case"

class KeyboardAccessTest < ApplicationSystemTestCase
  SHOWN_LINE = <<~JS
    (() => {
      const lines = [...document.querySelectorAll("[data-scene-target='line']")]
      return lines.findIndex((line) => !line.hidden)
    })()
  JS
  REACHABLE_H1 = <<~JS
    [...document.querySelectorAll("h1")]
      .filter((h) => !h.closest("[inert], [hidden]") && h.getClientRects().length > 0)
      .map((h) => h.innerText.trim())
  JS

  test "the onboarding dialogue is played to its choices with Enter and Space alone" do
    sign_in_as create_newcomer(name: "Quirrel")
    visit onboarding_path("character")
    assert_selector ".scene__caret", visible: :visible, wait: 15
    assert_equal "BODY", evaluate_script("document.activeElement.tagName")

    presses = 0
    until has_selector?(".scene__choices:not([hidden])", wait: 0.3) || presses > 40
      keys(presses.even? ? :enter : :space)
      presses += 1
    end

    assert_selector ".scene__choices:not([hidden])"
    assert_operator evaluate_script(SHOWN_LINE), :>, 0
    assert_equal "menuitem", evaluate_script("document.activeElement.getAttribute('role')")
    screenshot "keyboard-access/onboarding-choices"

    presses = 0
    until has_selector?("h1", text: "Accept project and sign in", visible: :all, wait: 0.4) || presses > 40
      keys(:enter)
      presses += 1
    end
    assert_equal [ "Accept project and sign in" ], evaluate_script(REACHABLE_H1)
    assert eventually { page.title == "Accept project and sign in · #{Keep::NAME}" },
           "the title stayed #{page.title.inspect} after the step changed"
  end

  test "focus stays on Continue between lines once it is used from the keyboard" do
    sign_in_as create_newcomer(name: "Quirrel")
    visit onboarding_path("character")
    assert_selector ".scene__caret", visible: :visible, wait: 15

    execute_script("document.querySelector('.scene__caret').focus()")
    keys(:enter)
    keys(:enter)
    assert_selector ".scene__caret", visible: :visible
    assert eventually { evaluate_script("document.activeElement.classList.contains('scene__caret')") },
           "focus left the Continue button after a line"
  end

  test "the tbh button counts Enter, Space and a pointer press once each" do
    sign_in_as create_user(username: "clicker")
    visit map_region_path("tbh")
    assert_selector ".tbh-spot__creature", visible: :visible
    assert_selector ".tbh-spot__bank", text: "0"

    execute_script("document.querySelector('.tbh-spot__creature').focus()")
    3.times { keys(:enter) }
    2.times { keys(:space) }
    assert_selector ".tbh-spot__bank", text: "5"

    find(".tbh-spot__creature").click
    assert_selector ".tbh-spot__bank", text: "6"

    execute_script(<<~JS)
      const creature = document.querySelector(".tbh-spot__creature")
      creature.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", bubbles: true }))
      creature.dispatchEvent(new MouseEvent("click", { bubbles: true, detail: 0 }))
      for (let i = 0; i < 5; i++) {
        creature.dispatchEvent(new KeyboardEvent("keydown", { key: "Enter", repeat: true, bubbles: true }))
        creature.dispatchEvent(new MouseEvent("click", { bubbles: true, detail: 0 }))
      }
    JS
    assert_selector ".tbh-spot__bank", text: "7"
    screenshot "keyboard-access/tbh"
  end

  test "a menu panel takes focus, keeps Tab inside, and returns focus on Escape" do
    member = sign_in_as create_user(username: "cornifer")
    Notification.record!(user: member, kind: :welcome, title: "Welcome", body: "Hello.", path: overview_path)
    visit overview_path
    assert_selector ".overview--explored"

    %w[alerts settings].each do |name|
      next unless has_selector?("button.band__button[data-panel='#{name}']", wait: 0)

      execute_script("document.querySelector(\"button.band__button[data-panel='#{name}']\").focus()")
      keys(:enter)
      inside = "document.querySelector(\".menu-panel[data-panel='#{name}']\").contains(document.activeElement)"
      assert evaluate_script(inside), "the #{name} panel opened without taking focus"

      12.times do
        keys(:tab)
        assert evaluate_script(inside), "Tab left the #{name} panel"
      end
      page.driver.browser.action.key_down(:shift).send_keys(:tab).key_up(:shift).perform
      assert evaluate_script(inside), "Shift+Tab left the #{name} panel"
      screenshot "keyboard-access/menu-#{name}"

      keys(:escape)
      assert_no_selector ".menu-panel[data-panel='#{name}']", visible: :visible
      assert_equal name, evaluate_script("document.activeElement.dataset.panel")
    end
  end

  test "the home, map region and onboarding pages each have one reachable h1 and their own title" do
    titles = {}
    headings = {}
    record = lambda do |name|
      settle_the_screen
      titles[name] = page.title
      headings[name] = evaluate_script(REACHABLE_H1)
    end

    sign_in_as create_newcomer(name: "Quirrel")
    visit onboarding_path("character")
    assert_selector ".scene"
    record.call("onboarding-character")
    Capybara.reset_sessions!

    sign_in_as create_newcomer(name: "Tiso", username: "tiso", onboarding_step: :first_project)
    visit onboarding_path("first_project")
    assert_selector ".scene"
    record.call("onboarding-first-project")
    Capybara.reset_sessions!

    sign_in_as create_user(username: "cornifer")
    visit overview_path
    assert_selector ".overview--explored"
    record.call("home")
    visit map_region_path(create_published_campaign.region_id)
    assert_selector ".map-panel"
    record.call("map-region")

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots/keyboard-access"))
    File.write(Rails.root.join("tmp/screenshots/keyboard-access/headings.json"),
               JSON.pretty_generate(titles: titles, headings: headings))

    headings.each { |name, found| assert_equal 1, found.size, "#{name} has #{found.size} reachable h1: #{found.inspect}" }
    assert_equal titles.size, titles.values.uniq.size, "pages share a title: #{titles.inspect}"
  end

  test "opening the quest board address directly goes to the home page" do
    sign_in_as create_user(username: "cornifer")
    visit quest_board_path

    assert_current_path overview_path
    assert_selector "turbo-frame##{QuestBoardComponent::FRAME_ID}", visible: :all
  end

  private

  def keys(key)
    page.driver.browser.action.send_keys(*Array(key)).perform
  end
end
