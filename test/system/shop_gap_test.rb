# frozen_string_literal: true

require "application_system_test_case"

class ShopGapTest < ApplicationSystemTestCase
  test "an item the member can't afford shows coins held against the price" do
    maker = create_veteran
    held = maker.spendable_coins
    laptop = ShopItem.create!(name: "Framework Laptop", tier: :micro, kind: :computers)
    laptop.shop_item_regions.create!(region: :usa, hours: 120)
    price = laptop.price_in("usa")

    sign_in_as(maker)
    visit shop_item_path(laptop, region: "usa")

    assert_selector "[role=meter][aria-valuenow='#{held}'][aria-valuemax='#{price}']"
    assert_text "#{held} of #{price} coins."
    screenshot "shop-gap-item"
    click_on "Your projects"
    assert_current_path projects_path
  end
end
