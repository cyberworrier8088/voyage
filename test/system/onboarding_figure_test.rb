# frozen_string_literal: true

require "application_system_test_case"

class OnboardingFigureTest < ApplicationSystemTestCase
  # Line index at which each figure first shows, from config/scenes/onboarding.yml.
  FIGURES = { 0 => "dozing", 1 => "slumped", 2 => "scratching", 4 => "awake" }.freeze

  test "the newcomer wakes up as the opening scene plays" do
    newcomer = create_newcomer(name: nil, email: "newcomer@example.com")
    sign_in_as(newcomer)

    visit onboarding_path(step: Onboarding::STEPS.first)
    assert_text "You're finally awake", wait: 10

    FIGURES.each do |index, figure|
      next_line until line_index == index

      assert_figure figure
      screenshot "onboarding-figure-#{figure}"
    end
  end

  private

  def assert_figure(figure)
    assert_selector "[data-scene-target=figure][data-key=#{figure}]:not([hidden])", visible: :all
    shown = evaluate_script(<<~JS)
      [ ...document.querySelectorAll("[data-scene-target=figure]") ].filter((f) => !f.hidden).map((f) => f.dataset.key)
    JS
    assert_equal [ figure ], shown
  end

  def line_index
    evaluate_script(<<~JS)
      window.Stimulus.getControllerForElementAndIdentifier(document.querySelector(".scene"), "scene").index
    JS
  end

  def next_line
    before = line_index
    find(".scene__lines").click
    find(".scene__lines").click if line_index == before
    assert_operator line_index, :>, before
  end
end
