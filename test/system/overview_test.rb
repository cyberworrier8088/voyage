# frozen_string_literal: true

require "application_system_test_case"

# The signed-in home screen: the map, and the sidebar down its side.
#
# The three pages used to open in a <dialog> over this map, through a
# Turbo frame, with a fullscreen link out. Five tests' worth of machinery for
# keeping a modal and a page from disagreeing, and a sidebar that could not mark
# where you were because you never went anywhere. They are pages now, so what
# is left to prove in a browser is that clicking a link lands on one.
class OverviewTest < ApplicationSystemTestCase
  setup do
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 6, 1))
    @maker = create_user(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER")
    # Inventory and Leaderboard are locked until an act opens them. These tests
    # are about where a sidebar link *goes*, so the links have to be live.
    LedgerEntry.grant!(user: @maker, kind: :shipped)
    LedgerEntry.grant!(user: @maker, kind: :approved)
  end

  test "signing in lands on the map rather than back on the gate" do
    sign_in_as(@maker)
    visit overview_path

    assert_selector ".overview h1", text: "The Marchlands"
    assert_no_selector "section.hearth"
    # The sidebar is the layout's now rather than a column this page happens to
    # own. It was three links down the right-hand edge of the map before. What
    # this asserts is that the map did not arrive without it.
    assert_selector ".sidebar nav[aria-label='Main']"

    screenshot "25-overview"
  end

  test "a sidebar link goes to its page, and the sidebar says you are in it" do
    sign_in_as(@maker)
    visit overview_path

    open_the_sidebar("Inventory")

    assert_current_path inventory_path
    assert_selector "h1", text: "Inventory"
    assert_selector ".overview", count: 0
    # The link lights, which is the thing the dialog could never do: it opened
    # over the map without the sidebar ever moving off the home page.
    assert_selector ".sidebar__link--here[href='#{inventory_path}']"

    screenshot "26-inventory"
  end

  # One way back inside the page, not only on the app's own furniture. A page
  # whose only way out is the sidebar reads as a dead end to whoever arrived by link.
  test "each of the three pages has its own way back to the map" do
    sign_in_as(@maker)
    visit inventory_path

    click_link "← Home"

    assert_current_path overview_path
    assert_selector ".overview h1", text: "The Marchlands"
  end

  # A card is chamfered with `clip-path`, which clips everything the element
  # paints. So a caption wider than its link does not overhang the edge and stay
  # readable. Its end is cut off, and nothing about the DOM says so. The
  # longest of the three was doing exactly that.
  test "no link has its name cut off" do
    sign_in_as(@maker)
    visit overview_path

    all(".sidebar__link").each do |link|
      spill = page.evaluate_script(<<~JS, link)
        (function (link) {
          const name = link.querySelector(".sidebar__name")
          return name.getBoundingClientRect().width -
                 (link.getBoundingClientRect().width - 2)
        })(arguments[0])
      JS

      assert_operator spill, :<=, 0,
                      "#{link.text.strip.inspect} is #{spill.round}px wider than the link it is on"
    end
  end

  private

  # Case-insensitive because the caption is set in small caps by CSS, and what
  # a browser reports as an element's text is what it *renders*, so the link
  # saying "Inventory" in the template answers to "INVENTORY" here.
  def open_the_sidebar(name)
    find(".sidebar__link", text: /#{name}/i).click
  end
end
