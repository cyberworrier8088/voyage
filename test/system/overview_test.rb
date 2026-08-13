# frozen_string_literal: true

require "application_system_test_case"

# The signed-in home screen: the map, the rail down its side, and the dialog
# the rail opens onto.
#
# All of it is in a browser because none of it is in the markup. The keys are
# plain links until hud_controller.js aims them at the frame, the dialog only
# exists once `showModal()` has been called on it, and whether the panel that
# lands in it is the real route or a stale copy of the last one is a question
# only a running page can answer.
class OverviewTest < ApplicationSystemTestCase
  setup do
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 6, 1))
    @maker = create_user(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER")
  end

  test "signing in lands on the map rather than back on the gate" do
    sign_in_as(@maker)
    visit root_path

    assert_selector ".overview h1", text: "The Marchlands"
    assert_no_selector "section.hearth"
    # The signpost is here, unlike on the gate: this is a home screen, and
    # everything else in the app has to be reachable from it.
    assert_selector "aside"

    screenshot "25-overview"
  end

  test "a rail key opens its page over the map without leaving the map" do
    sign_in_as(@maker)
    visit root_path

    open_the_rail("Inventory")

    assert_selector "dialog.hud[open]", text: "Your pack is empty"
    # Still on the overview. The panel arrived through a frame, so the address
    # bar has not moved and neither has the map behind it.
    assert_equal root_path, current_path

    screenshot "26-overview-panel"
  end

  # The promise the whole arrangement rests on: expanding the panel does not
  # open a fuller copy of it, it goes to the page the panel already *was*.
  test "fullscreen turns the panel into the page it was showing" do
    sign_in_as(@maker)
    visit root_path

    open_the_rail("Skills")
    assert_selector "dialog.hud[open]", text: "Nothing learned yet"

    click_link "⤢ Fullscreen"

    assert_current_path skills_path
    assert_selector "h2", text: "Skills"
    assert_no_selector "dialog.hud[open]"
    # And the page it landed on has no way out of a dialog it is not in.
    assert_no_link "⤢ Fullscreen"

    screenshot "27-skills-fullscreen"
  end

  # Turbo caches a page as it stood when you left it. Leave through the
  # fullscreen link — which is the one way out that leaves the dialog open —
  # and without the `turbo:before-cache` handler the back button restores a
  # modal over the map that nothing on screen ever opened, with no way to work
  # out what it is doing there.
  test "coming back from fullscreen does not bring the open dialog with it" do
    sign_in_as(@maker)
    visit root_path

    open_the_rail("Inventory")
    assert_selector "dialog.hud[open]"
    click_link "⤢ Fullscreen"
    assert_current_path inventory_path

    page.go_back

    assert_selector ".overview h1", text: "The Marchlands"
    assert_no_selector "dialog.hud[open]"
  end

  test "escape closes the panel and hands focus back to the key that opened it" do
    sign_in_as(@maker)
    visit root_path

    open_the_rail("Leaderboard")
    assert_selector "dialog.hud[open]"

    find("dialog.hud").send_keys(:escape)

    assert_no_selector "dialog.hud[open]"
    # Focus goes back where it came from. Left on <body>, a keyboard would have
    # to walk the whole page again to get back to the rail it was standing in.
    assert_equal "Leaderboard", focused_rail_key,
                 "focus did not come back to the key that opened the panel"
  end

  # The frame keeps whatever was last put in it, so without the reset on close
  # the second key opens onto the first key's panel and then swaps under the
  # reader once its own request lands.
  test "a second key does not open onto the first one's panel" do
    sign_in_as(@maker)
    visit root_path

    open_the_rail("Inventory")
    assert_selector "dialog.hud[open]", text: "Your pack is empty"
    find("dialog.hud").send_keys(:escape)
    assert_no_selector "dialog.hud[open]"

    open_the_rail("Leaderboard")

    assert_selector "dialog.hud[open]", text: "No standings yet"
    assert_no_selector "dialog.hud", text: "Your pack is empty"
  end

  # A plate is chamfered with `clip-path`, which clips everything the element
  # paints. So a caption wider than its key does not overhang the edge and stay
  # readable — its end is cut off, and nothing about the DOM says so. The
  # longest of the three was doing exactly that.
  test "no key has its name cut off" do
    sign_in_as(@maker)
    visit root_path

    all(".rail__key").each do |key|
      spill = page.evaluate_script(<<~JS, key)
        (function (key) {
          const name = key.querySelector(".rail__name")
          return name.getBoundingClientRect().width -
                 (key.getBoundingClientRect().width - 2)
        })(arguments[0])
      JS

      assert_operator spill, :<=, 0,
                      "#{key.text.strip.inspect} is #{spill.round}px wider than the key it is on"
    end
  end

  private

  # Case-insensitive because the caption is set in small caps by CSS, and what
  # a browser reports as an element's text is what it *renders* — so the key
  # saying "Inventory" in the template answers to "INVENTORY" here.
  def open_the_rail(name)
    find(".rail__key", text: /#{name}/i).click
  end

  def focused_rail_key
    page.evaluate_script(<<~JS)
      (function () {
        const key = document.activeElement && document.activeElement.closest(".rail__key")
        return key ? key.querySelector(".rail__name").textContent.trim() : null
      })()
    JS
  end
end
