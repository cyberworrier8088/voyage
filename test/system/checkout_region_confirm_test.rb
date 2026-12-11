# frozen_string_literal: true

require "application_system_test_case"

class CheckoutRegionConfirmTest < ApplicationSystemTestCase
  setup do
    @item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    @item.shop_item_regions.create!(region: :europe, hours: 1)
    @buyer = create_veteran(name: "Cornifer", address_first_name: "Corrin", address_last_name: "Mapwright",
                            address_line_1: "1 Hauptstrasse", city: "Berlin", postal_code: "10115", country: "DE")
  end

  test "a region name with spaces and brackets must be typed exactly to place the order" do
    label = ShopItemRegion::LABELS.fetch("europe")
    assert_match(/[ ()]/, label)

    sign_in_as @buyer
    visit shop_item_path(@item, region: "europe")
    click_on "Purchase"
    click_on "Ship here"
    click_on "Next"
    check "terms"

    fill_in "region_confirm", with: "USA"
    assert evaluate_script("document.getElementById('region_confirm').validity.patternMismatch")
    click_on "Place order"
    assert_empty @buyer.shop_orders

    fill_in "region_confirm", with: label
    assert_not evaluate_script("document.getElementById('region_confirm').validity.patternMismatch")
    screenshot "checkout_region_confirm"
    click_on "Place order"
    assert_text "placed"
    assert_equal "europe", @buyer.shop_orders.sole.region
  end
end
