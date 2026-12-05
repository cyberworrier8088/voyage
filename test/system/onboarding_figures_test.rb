# frozen_string_literal: true

require "application_system_test_case"

class OnboardingFiguresTest < ApplicationSystemTestCase
  test "the lazy tour figures are all loaded once the figures on stage are in" do
    visit root_path
    within(first(".landing-ticket")) do
      fill_in "Your email", with: "stranger@example.com"
      click_button "Start your voyage"
    end
    assert_current_path onboarding_path(step: "character")

    figures = <<~JS
      [ ...document.querySelectorAll(".scene__figure") ].map((img) =>
        ({ src: new URL(img.src).pathname, loading: img.loading, loaded: img.complete && img.naturalWidth > 0 }))
    JS
    assert_selector ".scene__figure", visible: :all, minimum: 10
    done = ->(state) { state.any? && state.all? { |figure| figure["loading"] == "eager" && figure["loaded"] } }
    state = eventually(timeout: 10) { evaluate_script(figures).then { |current| current if done.(current) } } || evaluate_script(figures)

    assert_operator state.size, :>, 10
    assert done.(state), state.reject { |figure| figure["loading"] == "eager" && figure["loaded"] }.inspect
    File.write(Rails.root.join("tmp/screenshots/onboarding-figures.json"), JSON.pretty_generate(state))
  end
end
