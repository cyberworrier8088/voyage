# frozen_string_literal: true

require "application_system_test_case"

class OnboardingIntroTest < ApplicationSystemTestCase
  SHOTS = Rails.root.join("tmp/screenshots/onboarding-flow")

  setup { FileUtils.mkdir_p(SHOTS) }

  test "a key press opens the dialogue at once, and sound starts off" do
    start_onboarding

    assert_selector ".scene--waiting"
    assert_no_selector ".scene__intro", visible: true
    assert_equal false, page.evaluate_script("document.querySelector('[data-controller~=scene]').classList.contains('scene--skipped')")

    find("body").send_keys("x")

    assert_selector ".scene--skipped", wait: 1
    assert_no_selector ".scene--waiting", wait: 1
    assert_selector ".scene__box", visible: true, wait: 1
    assert_nil page.evaluate_script("window.localStorage.getItem('keep:sound')")
    page.save_screenshot(SHOTS.join("intro-skipped-by-key.png"))
  end

  test "a click opens the dialogue at once, and the intro shows only once sound is switched on" do
    start_onboarding
    page.execute_script("window.localStorage.setItem('keep:sound', 'on')")
    visit current_path

    assert_selector ".scene__intro", text: "Sound on", visible: true
    find("[data-controller~=scene]").click

    assert_no_selector ".scene--waiting", wait: 1
    assert_selector ".scene__box", visible: true, wait: 1
    page.save_screenshot(SHOTS.join("intro-skipped-by-click.png"))
  end

  test "Enter on the focused skip link opens the skip dialog during the fade" do
    start_onboarding
    assert_selector ".scene--waiting"

    page.execute_script("document.querySelector('a.scene-skip').focus()")
    page.driver.browser.action.send_keys(:enter).perform

    assert_selector "dialog#skip-dialog[open]"
    assert_no_selector ".scene--skipped"
  end

  private

  def start_onboarding
    visit root_path
    find("#email").set("intro@example.com")
    first("form.landing-ticket button[type=submit]").click
    assert_selector "[data-controller~=scene]"
  end
end
