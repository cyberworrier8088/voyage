# frozen_string_literal: true

require "application_system_test_case"

class OnboardingBackdropTest < ApplicationSystemTestCase
  BACKDROP = <<~JS
    (() => {
      const video = document.querySelector("video.scene__bg")
      return video && { live: video.dataset.live ?? null, paused: video.paused, currentTime: video.currentTime,
                        count: document.querySelectorAll("video.scene__bg").length }
    })()
  JS

  test "the backdrop video plays after a hero redirect" do
    visit root_path
    within(first(".landing-ticket")) do
      fill_in "Your email", with: "backdrop@example.com"
      click_button "Start your voyage"
    end
    assert_current_path onboarding_path(step: "character")
    assert_selector "video.scene__bg[data-live='true']", visible: :all
    sleep 1.5

    state = evaluate_script(BACKDROP)
    page.save_screenshot(Rails.root.join("tmp/screenshots/onboarding-backdrop-after-redirect.png"))

    assert_equal "true", state["live"]
    assert_equal 1, state["count"]
    assert_equal false, state["paused"]
    assert_operator state["currentTime"], :>, 0
  end

  test "a reload keeps one backdrop video that plays" do
    visit onboarding_path(step: "character")
    assert_selector "video.scene__bg", visible: :all
    sleep 1.5

    state = evaluate_script(BACKDROP)
    assert_equal 1, state["count"]
    assert_equal false, state["paused"]
    assert_operator state["currentTime"], :>, 0
  end
end
