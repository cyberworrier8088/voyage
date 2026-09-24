# frozen_string_literal: true

require "application_system_test_case"

class GameFeelTest < ApplicationSystemTestCase
  setup do
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 6, 1))

    @maker = create_user(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER")

    create_project(user: @maker, title: "Wayward Compass",
                   description: "A pocket cartographer that redraws the map as you walk it.",
                   hackatime_names: %w[wayward-compass])
  end

  test "nothing in the kit lights for a pointer alone" do
    visit root_path

    unpaired = hover_selectors.reject { |selector| paired_with_focus?(selector) }

    assert_empty unpaired,
                 "these answer a pointer and not a keyboard: #{unpaired.join(" | ")}"
  end

  test "the ship moment deals itself out and leaves nothing behind" do
    project = @maker.projects.first
    project.ship!(actor: @maker)
    sign_in_as(@maker)
    visit project_path(project)

    assert_selector ".outcome[data-outcome-played]"

    assert_no_selector ".outcome--staged"
    assert_no_selector ".outcome__step--waiting", visible: :all
    assert_selector ".outcome .meter", visible: :all

    screenshot "25-ship-moment"
  end

  test "the ship moment can be cut short" do
    project = @maker.projects.first
    project.ship!(actor: @maker)
    sign_in_as(@maker)
    visit project_path(project)

    assert_selector ".outcome[data-outcome-played]"
    find("body").send_keys(:escape)

    assert_no_selector ".outcome--staged"
    assert_no_selector ".outcome__step--waiting", visible: :all
  end

  private

  def hover_selectors
    page.evaluate_script(<<~JS)
      (function () {
        const walk = (rule) =>
          rule.cssRules ? Array.from(rule.cssRules).flatMap(walk) : [rule]

        return Array.from(document.styleSheets)
          .flatMap((sheet) => {
            try { return Array.from(sheet.cssRules) } catch { return [] }
          })
          .flatMap(walk)
          .map((rule) => rule.selectorText)
          .filter((selector) => selector && selector.includes(":hover"))
      })()
    JS
  end

  DECORATIONS = /\.choice::before|group-hover|\.field:hover:not\(:focus\)/

  def paired_with_focus?(selector)
    selector.include?(":focus") || selector.match?(DECORATIONS)
  end
end
