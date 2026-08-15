# frozen_string_literal: true

require "application_system_test_case"

# The motion layer, and the promises it is not allowed to break.
#
# Everything here is asserted in a browser because none of it exists anywhere
# else: a Stimulus controller that never ran, an animation that never played and
# a focus ring that was clipped away all render as perfectly good HTML.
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

  # A card is chamfered with `clip-path`, and `clip-path` clips an element's
  # whole rendering — the focus outline with it. So the ring has to live inside
  # the clip, and this is the only thing in the suite that can tell whether it
  # is being painted at all. Get it wrong and nothing fails, nothing looks
  # different, and a keyboard simply loses its place in the grid.
  test "a card that has the keyboard says so" do
    sign_in_as(@maker)
    visit projects_path

    card = find(".plate.key-lift", match: :first)
    assert_equal "2px", ring_width(card), "a resting card is already wearing a focus ring"

    focus(card)

    assert_equal "4px", ring_width(card),
                 "the focus ring on a chamfered card is not being painted"
    # The ring is the plate's own edge, so it has to be lit as well as widened:
    # four pixels in the resting colour is not a focus mark.
    assert_equal token("--color-brass-400"), edge_colour(card),
                 "the focus ring is the right width but not lit"

    screenshot "22-card-focused"
  end

  # Every lift and every light in the kit answers focus as well as the pointer.
  # Asserted as a rule about the stylesheet rather than about one card, because
  # what this really guards against is the ninth hover-only thing being added
  # six months from now.
  test "nothing in the kit lights for a pointer alone" do
    visit root_path

    unpaired = hover_selectors.reject { |selector| paired_with_focus?(selector) }

    assert_empty unpaired,
                 "these answer a pointer and not a keyboard: #{unpaired.join(" | ")}"
  end

  # The stat plates count up to themselves. What matters is the number left on
  # screen, so that is what is asserted: the controller may animate however it
  # likes as long as it puts the server's own string back.
  test "a stat counts up and lands on the number the server sent" do
    sign_in_as(@admin)
    visit admin_root_path

    settle_the_screen
    assert_selector "[data-controller=tally]", text: User.count.to_s

    # And the tabular figures are on, which is what stops the label under a
    # running number from shuffling sideways with every frame.
    assert_equal "tabular-nums",
                 computed(find("[data-controller=tally]", match: :first), "fontVariantNumeric")

    # Everything above this line would pass just as well if the controller had
    # never loaded — a number that was never animated and one that has finished
    # animating are the same DOM, which is exactly what the reduced-motion test
    # relies on. So the count is started again on purpose and caught in the act,
    # once the first one has finished and the text is the server's own again.
    restart_the_count
    assert_selector "[data-tally-counting]", visible: :all,
                    text: /\d/
    settle_the_screen
    assert_selector "[data-controller=tally]", text: User.count.to_s

    screenshot "23-admin-tallies"
  end

  # --- The ship moment ------------------------------------------------------

  # The sequence exists nowhere but in a browser: the server sends one finished
  # panel either way, and whether it was dealt out a beat at a time or simply
  # appeared is a difference no integration test can see.
  test "the ship moment deals itself out and leaves nothing behind" do
    project = @maker.projects.first
    project.ship!(actor: @maker)
    sign_in_as(@maker)
    visit project_path(project)

    # It played. Asserted through the marker the controller leaves rather than
    # by catching the staged class mid-sequence, which is a race the test would
    # lose about one time in ten and never on the machine it was written on.
    assert_selector ".ceremony[data-ceremony-played]"

    # And it finished. `assert_no_selector` waits, which is the right kind of
    # waiting here: the sequence runs on `setTimeout` beats rather than on CSS
    # animations, so `settle_the_screen` would look at an empty animation list
    # between two beats and call the screen still.
    #
    # Every beat visible, the staged class gone, and — the part that actually
    # breaks — nothing left armed: a `data-arm` still on the page is a meter or
    # a count whose turn never came.
    assert_no_selector ".ceremony--staged"
    assert_no_selector ".ceremony__step--waiting", visible: :all
    assert_no_selector "[data-arm]", visible: :all
    assert_selector ".ceremony [data-controller=meter]", visible: :all

    screenshot "25-ship-moment"
  end

  # Esc, a click, and the key that says so all do the same thing, and the thing
  # they do is show the rest. Somebody who does not want to watch a sequence
  # must never be watching it to find out what happened.
  test "the ship moment can be cut short" do
    project = @maker.projects.first
    project.ship!(actor: @maker)
    sign_in_as(@maker)
    visit project_path(project)

    assert_selector ".ceremony[data-ceremony-played]"
    find("body").send_keys(:escape)

    assert_no_selector ".ceremony--staged"
    assert_no_selector ".ceremony__step--waiting", visible: :all
    assert_no_selector "[data-arm]", visible: :all
  end

  private

  # Hands the stat plate to a fresh controller, which starts a fresh count.
  #
  # Replacing the node rather than reloading the page is what makes this
  # deterministic: the count lasts well under a second, so watching for the one
  # the page load started is a race against how busy the machine is. Only safe
  # once that first count has settled — the clone inherits whatever text is on
  # screen at the time, and a half-counted number would become the new
  # controller's idea of the final value.
  def restart_the_count
    page.execute_script(<<~JS)
      const stat = document.querySelector("[data-controller=tally]")
      stat.replaceWith(stat.cloneNode(true))
    JS
  end

  # Every selector in the app's own stylesheet that reacts to `:hover`, with the
  # nested rules inside media queries and layers walked out flat.
  def hover_selectors
    # An expression and not a script: `evaluate_script` wraps what it is given
    # in `return (...)`, so a `const` on the first line is a syntax error.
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

  # A selector is paired if it mentions focus itself, or if it is one of the
  # decorations riding on a control that answers focus elsewhere: the glyph
  # brightening inside a toast, the pointer beside an answer in the scene, and
  # anything driven by `group-hover`, which sits inside a card whose own frame
  # does the focus work through `group-focus-visible`.
  DECORATIONS = /toast__dismiss|\.choice::before|group-hover|link-wavy/

  def paired_with_focus?(selector)
    selector.include?(":focus") || selector.match?(DECORATIONS)
  end

  def focus(element)
    # `focusVisible: true` because the ring is `:focus-visible` and a scripted
    # focus would otherwise be treated as a mouse's.
    page.evaluate_script("arguments[0].focus({ focusVisible: true })", element)
  end

  def computed(element, property)
    page.evaluate_script("getComputedStyle(arguments[0])[arguments[1]]", element, property)
  end

  # The plate's fill is inset by the width of its edge, so how far in the fill
  # sits is how wide the edge is drawn.
  def ring_width(element)
    page.evaluate_script("getComputedStyle(arguments[0], '::before').insetBlockStart", element)
  end

  def edge_colour(element)
    page.evaluate_script(
      "getComputedStyle(arguments[0]).getPropertyValue('--plate-edge').trim()", element
    )
  end

  # Read off `:root` rather than written out here, so the test says "the brass
  # the kit calls brass" instead of pinning a hex the palette is free to change.
  def token(name)
    page.evaluate_script(
      "getComputedStyle(document.documentElement).getPropertyValue(arguments[0]).trim()", name
    )
  end
end
