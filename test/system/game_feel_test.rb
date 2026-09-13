# frozen_string_literal: true

require "application_system_test_case"

# Motion/animation assertions that only a browser can see (Stimulus controllers,
# CSS animations, focus rings), which all render as valid HTML even when broken.
class GameFeelTest < ApplicationSystemTestCase
  setup do
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 6, 1))

    @maker = create_user(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER")
    @admin = create_user(admin: true, name: "Quirrel", email: "quirrel@example.com",
                         slack_id: "U0GATEKEEPER")

    create_project(user: @maker, title: "Wayward Compass",
                   description: "A pocket cartographer that redraws the map as you walk it.",
                   hackatime_names: %w[wayward-compass])
  end

  test "a card that has the keyboard wears the focus ring" do
    sign_in_as(@maker)
    visit projects_path

    card = find(".plate.lift", match: :first)
    assert_not ringed?(card), "a resting card is already wearing a focus ring"

    focus(card)
    settle_the_screen

    assert ringed?(card), "the focus ring on a card is not being painted"
    assert_operator lift_of(card), :<, 0, "a focused card should lift like a hovered one"

    screenshot "22-card-focused"
  end

  test "a key that has the keyboard wears the focus ring and lifts" do
    sign_in_as(@maker)
    visit projects_path

    key = find(".key.key--primary", match: :first)
    assert_not ringed?(key)

    focus(key)
    settle_the_screen

    assert ringed?(key), "the focus ring on a key is not being painted"
    assert_operator lift_of(key), :<, 0, "a focused key should lift"
  end

  test "pressing a key drops it onto its shadow and the spring plays on release" do
    sign_in_as(@maker)
    visit projects_path

    key = find(".key.key--secondary", match: :first)
    page.driver.browser.action.move_to(key.native).click_and_hold.perform
    assert_selector ".key.is-pressed"
    settle_the_screen
    assert_operator lift_of(key), :>, 0, "a pressed key should sit down on its shadow"

    page.driver.browser.action.release.perform
    assert_no_selector ".key.is-pressed"
  end

  test "nothing in the kit lights for a pointer alone" do
    visit root_path

    unpaired = hover_selectors.reject { |selector| paired_with_focus?(selector) }

    assert_empty unpaired,
                 "these answer a pointer and not a keyboard: #{unpaired.join(" | ")}"
  end

  test "a stat prints the server's number in tabular figures" do
    sign_in_as(@admin)
    visit admin_root_path

    settle_the_screen
    assert_selector ".tally", text: User.count.to_s
    assert_equal "tabular-nums",
                 computed(find(".tally", match: :first), "fontVariantNumeric")

    screenshot "23-admin-tallies"
  end

  test "nothing on the page animates itself on arrival" do
    sign_in_as(@admin)
    visit admin_root_path

    assert_empty running_animations,
                 "these play on page load: #{running_animations.join(" | ")}"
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

  def running_animations
    page.evaluate_script(<<~JS)
      (function () {
        return document.getAnimations()
          .filter((animation) => animation.effect &&
                                 animation.effect.getComputedTiming().iterations !== Infinity)
          .map((animation) => {
            const target = animation.effect.target
            return `${animation.animationName || animation.constructor.name} on ` +
                   `${target ? target.tagName.toLowerCase() + "." + target.className : "?"}`
          })
      })()
    JS
  end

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

  def focus(element)
    page.evaluate_script("arguments[0].focus({ focusVisible: true })", element)
  end

  def computed(element, property)
    page.evaluate_script("getComputedStyle(arguments[0])[arguments[1]]", element, property)
  end

  # The focus ring is the last layer of the box shadow, in the focus colour.
  def ringed?(element)
    computed(element, "boxShadow").include?(token("--color-blue-500"))
  end

  # Vertical travel in px: negative is up, positive is down.
  def lift_of(element)
    page.evaluate_script(<<~JS, element)
      (function (el) {
        const matrix = new DOMMatrixReadOnly(getComputedStyle(el).transform)
        return matrix.m42
      })(arguments[0])
    JS
  end

  def token(name)
    hex = page.evaluate_script(
      "getComputedStyle(document.documentElement).getPropertyValue(arguments[0]).trim()", name
    )
    channels = hex.delete("#").scan(/../).map { |pair| pair.to_i(16) }
    "rgb(#{channels.join(', ')})"
  end
end
