# frozen_string_literal: true

require "application_system_test_case"

class HomeReelTest < ApplicationSystemTestCase
  test "the prize reel scrolls on its own, by hand, and wraps around" do
    4.times do |i|
      item = ShopItem.create!(name: "Prize #{i}", status: :active)
      item.image.attach(screenshot_upload)
      item.shop_item_regions.create!(region: :usa, hours: i + 1)
    end

    visit root_path

    reel = find(".landing-reel")
    execute_script("arguments[0].scrollIntoView({ block: 'center', behavior: 'instant' })", reel)
    assert_equal "auto", evaluate_script("getComputedStyle(arguments[0]).overflowX", reel)

    start = evaluate_script("arguments[0].scrollLeft", reel)
    sleep 1
    assert_operator evaluate_script("arguments[0].scrollLeft", reel), :>, start

    half = evaluate_script("arguments[0].scrollWidth / 2", reel)
    execute_script("arguments[0].scrollLeft = arguments[1] + 30", reel, half)
    sleep 0.3
    assert_operator evaluate_script("arguments[0].scrollLeft", reel), :<, half

    execute_script("arguments[0].scrollLeft = 400", reel)
    image = reel.all(".landing-reel__card img").map(&:native).find { |img| img.rect.x.between?(400, 900) }
    page.driver.browser.action.click_and_hold(image).move_by(-150, 0).move_by(-150, 0).release.perform
    assert_in_delta 700, evaluate_script("arguments[0].scrollLeft", reel), 40

    screenshot "home-reel-scrolled"
  end
end
