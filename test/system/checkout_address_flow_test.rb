# frozen_string_literal: true

require "application_system_test_case"

class CheckoutAddressFlowTest < ApplicationSystemTestCase
  setup do
    @item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    @item.shop_item_regions.create!(region: :usa, hours: 1)
    @buyer = create_veteran(name: "Cornifer", address_first_name: "Corrin", address_last_name: "Mapwright",
                            address_line_1: "1 Crossroads Way", city: "Dirtmouth", state: "VT",
                            postal_code: "05401", country: "US")
  end

  test "the buyer confirms the name and address from Hack Club, and fulfilment sees it with the notes" do
    sign_in_as @buyer
    visit shop_item_path(@item, region: "usa")
    click_on "Purchase"

    assert_text "Shop region: #{ShopItemRegion::LABELS.fetch('usa')}"
    assert_text "Corrin Mapwright"
    assert_text "1 Crossroads Way"
    screenshot "checkout_address_step"

    check "address_confirm"
    click_on "Next"
    fill_in "user_note", with: "Leave it at the front desk"
    click_on "Next"
    check "terms"
    click_on "Next"
    fill_in "region_confirm", with: ShopItemRegion::LABELS.fetch("usa")
    click_on "Place order"
    assert_text "placed"

    order = @buyer.shop_orders.sole
    assert_equal "Corrin Mapwright", order.shipping_name
    assert_equal "1 Crossroads Way\nDirtmouth, VT, 05401\nUS", order.shipping_address

    sign_in_as create_user(name: "Iselda", role: :fulfiller)
    visit fulfilment_order_path(order)

    assert_text "Corrin Mapwright"
    assert_text "1 Crossroads Way"
    assert_text "Leave it at the front desk"
    screenshot "fulfilment_order_address"
  end
end
