# frozen_string_literal: true

require "application_system_test_case"

# The signed-in home screen: the map, and the sidebar down its side.
class OverviewTest < ApplicationSystemTestCase
  setup do
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 6, 1))
    @maker = create_user(name: "Cornifer", email: "cornifer@example.com", slack_id: "U0MAPMAKER")
    # Grants unlock Inventory/Leaderboard so the sidebar links are live to test.
    LedgerEntry.grant!(user: @maker, kind: :shipped)
    LedgerEntry.grant!(user: @maker, kind: :approved)
  end

  test "signing in lands on the map rather than back on the gate" do
    sign_in_as(@maker)
    visit overview_path

    assert_selector ".overview h1", text: "The Marchlands"
    assert_no_selector "section.hearth"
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
    assert_selector ".sidebar__link--here[href='#{inventory_path}']"

    screenshot "26-inventory"
  end

  test "each of the three pages has its own way back to the map" do
    sign_in_as(@maker)
    visit inventory_path

    click_link "← Home"

    assert_current_path overview_path
    assert_selector ".overview h1", text: "The Marchlands"
  end

  # A caption wider than its link gets clipped by the card's `clip-path`
  # without the DOM ever showing it — the longest of the three was doing this.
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

  # Case-insensitive: CSS renders the caption in small caps, and Capybara reads rendered text.
  def open_the_sidebar(name)
    find(".sidebar__link", text: /#{name}/i).click
  end
end
