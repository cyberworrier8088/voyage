# frozen_string_literal: true

require "application_system_test_case"

# Motion/animation assertions that only a browser can see (Stimulus controllers,
# CSS animations, focus rings) — all render as valid HTML even when broken.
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

  # clip-path on the chamfered card clips the focus outline too, so the ring
  # must be drawn inside the clip — this is the only test that catches that.
  test "a card that has the keyboard says so" do
    sign_in_as(@maker)
    visit projects_path

    card = find(".card.lift", match: :first)
    assert_equal "2px", ring_width(card), "a resting card is already wearing a focus ring"

    focus(card)

    assert_equal "4px", ring_width(card),
                 "the focus ring on a chamfered card is not being painted"
    # The ring is the card's own edge; it must be lit, not just widened.
    assert_equal token("--color-brass-400"), edge_colour(card),
                 "the focus ring is the right width but not lit"

    screenshot "22-card-focused"
  end

  # Stylesheet-wide rule, not per-card, to catch new hover-only styles added later.
  test "nothing in the kit lights for a pointer alone" do
    visit root_path

    unpaired = hover_selectors.reject { |selector| paired_with_focus?(selector) }

    assert_empty unpaired,
                 "these answer a pointer and not a keyboard: #{unpaired.join(" | ")}"
  end

  # No count-up animation; guards tabular-nums so the label doesn't shift
  # between a 2-digit and 4-digit value.
  test "a stat prints the server's number in tabular figures" do
    sign_in_as(@admin)
    visit admin_root_path

    settle_the_screen
    assert_selector ".tally", text: User.count.to_s
    assert_equal "tabular-nums",
                 computed(find(".tally", match: :first), "fontVariantNumeric")

    screenshot "23-admin-tallies"
  end

  # No entrance animations: nothing should be running the moment the doc is ready.
  test "nothing on the page animates itself on arrival" do
    sign_in_as(@admin)
    visit admin_root_path

    assert_empty running_animations,
                 "these play on page load: #{running_animations.join(" | ")}"
  end

  # --- The ship moment ------------------------------------------------------

  # Only a browser can see whether the panel was dealt out beat-by-beat vs.
  # appearing at once — server sends the same finished HTML either way.
  test "the ship moment deals itself out and leaves nothing behind" do
    project = @maker.projects.first
    project.ship!(actor: @maker)
    sign_in_as(@maker)
    visit project_path(project)

    # Checks the controller's marker instead of catching the staged class
    # mid-sequence, which would be flaky.
    assert_selector ".outcome[data-outcome-played]"

    # assert_no_selector waits; settle_the_screen wouldn't work here since the
    # sequence runs on setTimeout beats, not CSS animations.
    assert_no_selector ".outcome--staged"
    assert_no_selector ".outcome__step--waiting", visible: :all
    assert_selector ".outcome .meter", visible: :all

    screenshot "25-ship-moment"
  end

  # Esc, click, and the skip button all jump straight to the finished state.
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

  # Finite (non-infinite) animations currently running, named by keyframes +
  # element. Infinite ones (campfire, notification dot, cursor, spinner) are
  # deliberately ambient and excluded.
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

  # All :hover selectors in the app stylesheet, flattening rules nested in
  # media queries/layers.
  def hover_selectors
    # Must be an expression, not statements: evaluate_script wraps this in
    # `return (...)`, so a leading `const` would be a syntax error.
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

  # Decorations that ride on a control whose focus handling lives elsewhere
  # (toast glyph, scene choice pointer, group-hover elements inside a card
  # that uses group-focus-visible on its own frame).
  DECORATIONS = /toast__dismiss|\.choice::before|group-hover|link-wavy/

  def paired_with_focus?(selector)
    selector.include?(":focus") || selector.match?(DECORATIONS)
  end

  def focus(element)
    # focusVisible: true — the ring is :focus-visible, which ignores scripted focus otherwise.
    page.evaluate_script("arguments[0].focus({ focusVisible: true })", element)
  end

  def computed(element, property)
    page.evaluate_script("getComputedStyle(arguments[0])[arguments[1]]", element, property)
  end

  # The fill's inset equals the edge's drawn width.
  def ring_width(element)
    page.evaluate_script("getComputedStyle(arguments[0], '::before').insetBlockStart", element)
  end

  def edge_colour(element)
    page.evaluate_script(
      "getComputedStyle(arguments[0]).getPropertyValue('--card-edge').trim()", element
    )
  end

  # Read from :root rather than hardcoded, so the palette stays free to change.
  def token(name)
    page.evaluate_script(
      "getComputedStyle(document.documentElement).getPropertyValue(arguments[0]).trim()", name
    )
  end
end
