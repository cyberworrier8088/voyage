# frozen_string_literal: true

require "application_system_test_case"

# The app as it appears to someone whose system is set to reduce motion.
#
# Its own file because it needs its own browser: `prefers-reduced-motion` comes
# from an OS setting, Firefox reads it from a pref, and a pref has to be handed
# over at launch. There is no flipping it from inside a running page.
#
# What is being defended is the difference between honouring the request and
# writing the media query. The movement comes off; every state the movement was
# signalling stays, because someone who finds animation unpleasant has not
# asked to be told less about what the app is doing.
class ReducedMotionTest < ApplicationSystemTestCase
  driven_by :headless_firefox_still

  setup do
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 6, 1))
    @maker = create_user(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER")

    create_project(user: @maker, title: "Wayward Compass",
                   description: "A pocket cartographer that redraws the map as you walk it.",
                   hackatime_names: %w[wayward-compass])
  end

  test "the movement comes off and the states stay" do
    sign_in_as(@maker)
    visit projects_path

    assert page.evaluate_script("window.matchMedia('(prefers-reduced-motion: reduce)').matches"),
           "this browser was not launched preferring reduced motion"

    # Gone rather than merely quicker. A page that still fades itself in over a
    # quarter of a second has not honoured the request, it has negotiated.
    assert_equal "none", computed(find(".reveal", match: :first), "animationName"),
                 "panels still deal themselves in"

    card = find(".plate.key-lift", match: :first)
    assert_equal "none", computed(card, "transitionProperty"),
                 "the kit is still transitioning"

    focus(card)

    assert_equal "none", computed(card, "transform"), "the lift survived reduced motion"
    # The state, which is not movement and does not come off: a card with the
    # keyboard on it still says so, in the same brass as everywhere else.
    assert_equal "4px", ring_width(card), "reduced motion took the focus ring with it"

    screenshot "24-reduced-motion"
  end

  # The tally is a number changing forty times a second. That is motion whether
  # or not anything travels across the screen, so the controller declines to run
  # and leaves the figure the server rendered exactly where it was.
  #
  # Asserted without settling first, on purpose: under reduced motion the number
  # is never anything but final, so it is already right on the first look. The
  # same assertion after a wait would pass even if the count had run.
  test "a stat is the number, without the count" do
    admin = create_user(admin: true, name: "Quirrel", email: "quirrel@example.com",
                        slack_id: "U0GATEKEEPER")
    sign_in_as(admin)
    visit admin_root_path

    # The count never started. A number that was never animated and one that
    # has finished animating are the same DOM, so the controller says which it
    # is while it runs, and this is the assertion that could not be written
    # without it.
    assert_selector "[data-controller=tally]", minimum: 1
    assert_no_selector "[data-tally-counting]", visible: :all

    assert_selector "[data-controller=tally]", text: User.count.to_s
  end

  # The ship moment is the loudest thing on the site and the easiest to get
  # wrong here: a panel that deals itself out over a second is motion whether
  # or not anything slides, and the failure mode of half-honouring the request
  # is somebody never seeing the beats that were still queued.
  #
  # So the sequence does not run at all, which is a different thing from
  # running silently: every beat is on screen at once, and the marker the
  # controller leaves when it stages is absent.
  test "the ship moment does not play, and nothing is missing because of it" do
    project = @maker.projects.first
    project.ship!(actor: @maker)
    sign_in_as(@maker)
    visit project_path(project)

    assert_selector ".ceremony"
    assert_no_selector "[data-ceremony-played]", visible: :all
    assert_no_selector ".ceremony--staged"
    assert_no_selector ".ceremony__step--waiting", visible: :all

    # The words all arrived, including the beat a sequence would have shown
    # last. Nothing here is behind an animation that was never allowed to run.
    assert_text "Shipped."
    assert_text "coins"
    assert_selector ".ceremony__step", count: 4

    screenshot "26-ship-moment-still"
  end

  private

  def focus(element)
    page.evaluate_script("arguments[0].focus({ focusVisible: true })", element)
  end

  def computed(element, property)
    page.evaluate_script("getComputedStyle(arguments[0])[arguments[1]]", element, property)
  end

  def ring_width(element)
    page.evaluate_script("getComputedStyle(arguments[0], '::before').insetBlockStart", element)
  end
end
