# frozen_string_literal: true

require "application_system_test_case"

class ShopMobileTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, options: { name: :mobile_chrome } do |options|
    options.add_emulation(device_metrics: { width: MobileViewport::WIDTH, height: MobileViewport::HEIGHT,
                                            pixelRatio: 2, touch: true, mobile: true })
  end

  setup do
    30.times do |i|
      ShopItem.create!(name: "Item #{i}", tier: :micro, kind: :fun).shop_item_regions.create!(region: :usa, hours: i + 1)
    end
    sign_in_as(create_veteran(username: "madeline", name: "Madeline", address_first_name: "Madeline",
                              address_last_name: "Summit", address_line_1: "1 Summit Way", city: "Celeste",
                              state: "VT", postal_code: "05401", country: "US"))
  end

  test "price keys, list rows and checkout fit a phone" do
    visit shop_path(region: "usa")
    screenshot "shop-mobile-top"
    page.execute_script("document.querySelectorAll('.shop-card')[11].scrollIntoView({ block: 'center' })")
    screenshot "shop-mobile-short"
    assert_equal price_height("Item 0"), price_height("Item 11"), "the price key on a card the member can't afford wraps"

    visit shop_path(region: "usa", view: "list")
    screenshot "shop-mobile-list"
    price, heart = page.evaluate_script(<<~JS)
      [".shop-price", ".save-item"].map((s) => {
        const box = document.querySelector(`.shop-slot ${s}`).getBoundingClientRect()
        return [box.left, box.right]
      })
    JS
    assert_operator price[1], :<=, heart[0], "the save button covers the price in list view"

    visit shop_item_path(ShopItem.find_by!(name: "Item 0"), region: "usa")
    screenshot "shop-mobile-item"
    click_on "Purchase"
    screenshot "shop-mobile-checkout"
  end

  test "a swipe over the item cards scrolls the shop" do
    visit shop_path(region: "usa")
    assert_selector ".shop-card", minimum: 30

    before = scroll_offsets
    card = find_all(".shop-card")[2].rect
    swipe(from: [ card.x + 20, 700 ], to: [ card.x + 20, 200 ])
    settle_the_screen

    scrolled = eventually { scroll_offsets != before }
    screenshot "shop-mobile-scrolled"
    assert scrolled, "swiping over the shop cards did not scroll the page or the item list"
  end

  private

  def price_height(name)
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll(".shop-card")].find((c) => c.querySelector(".shop-card__name").textContent === "#{name}")
        .querySelector(".shop-price").getBoundingClientRect().height
    JS
  end

  def scroll_offsets
    page.evaluate_script("[window.scrollY, document.querySelector('.shop-book .plate-scroll').scrollTop]")
  end

  def swipe(from:, to:)
    browser = page.driver.browser
    browser.execute_cdp("Input.dispatchTouchEvent", type: "touchStart", touchPoints: [ { x: from[0], y: from[1] } ])
    10.times do |i|
      step = (i + 1) / 10.0
      browser.execute_cdp("Input.dispatchTouchEvent", type: "touchMove",
                          touchPoints: [ { x: from[0], y: from[1] + ((to[1] - from[1]) * step) } ])
    end
    browser.execute_cdp("Input.dispatchTouchEvent", type: "touchEnd", touchPoints: [])
  end
end
