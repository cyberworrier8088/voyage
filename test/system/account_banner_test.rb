# frozen_string_literal: true

require "application_system_test_case"

class AccountBannerTest < ApplicationSystemTestCase
  setup do
    @user = create_veteran(username: "ada", first_name: "Ada", last_name: "L")
    sign_in_as(@user)
  end

  test "the header stays usable while the last-name banner shows" do
    { "wide" => 1400, "narrow" => 700 }.each do |name, width|
      page.current_window.resize_to(width, 1100)
      visit projects_path

      assert_selector ".verify-banner", text: /last name/i
      assert_header_uncovered
      screenshot "account-banner-#{name}"

      find("button[aria-label=Notifications]").click
      assert_selector ".menu-panel[data-panel=alerts]", visible: :visible
      assert_on_top ".menu-panel[data-panel=alerts]"
      screenshot "account-banner-#{name}-notifications"
      send_keys :escape

      find("button[aria-label=Settings]").click
      assert_selector ".menu-panel[data-panel=settings]", visible: :visible
      assert_on_top ".menu-panel[data-panel=settings]"
      send_keys :escape

      click_on "Why?"
      assert_selector "#last-name-dialog[open]"
      screenshot "account-banner-#{name}-dialog"
      send_keys :escape
    end

    page.current_window.resize_to(1400, 1100)
    visit overview_path
    assert_selector ".verify-banner", text: /last name/i
    assert_header_uncovered
    screenshot "account-banner-map"
  end

  private

  def assert_header_uncovered
    [ ".band__logo", "button[aria-label=Notifications]", "button[aria-label=Settings]" ].each do |selector|
      assert_on_top selector
    end

    banner = find(".verify-banner").rect
    band = find(".band__menu").rect
    assert_operator banner.y, :>=, band.y + band.height, "the banner overlaps the header"
  end

  def assert_on_top(selector)
    on_top = page.evaluate_script(<<~JS, selector)
      (() => {
        const el = document.querySelector(arguments[0])
        const box = el.getBoundingClientRect()
        const hit = document.elementFromPoint(box.left + box.width / 2, box.top + box.height / 2)
        return el.contains(hit)
      })()
    JS
    assert on_top, "#{selector} is covered by another element"
  end
end
