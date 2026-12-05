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

    assert_text "Region: #{ShopItemRegion::LABELS.fetch('usa')}"
    assert_text "Corrin Mapwright"
    assert_text "1 Crossroads Way"
    screenshot "checkout_address_step"

    click_on "Ship here"
    fill_in "user_note", with: "Leave it at the front desk"
    click_on "Next"
    check "terms"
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
    assert_text "Confirmed by the buyer at checkout."
    screenshot "fulfilment_order_address"

    find("summary", text: "Edit address").click
    fill_in "shipping_shop_order_shipping_address", with: "2 Lake Road\nBlue Lake, VT, 05401\nUS"
    click_on "Save address"
    assert_text "Address saved."
    assert_text "Edited by Iselda."
    assert_no_text "Confirmed by the buyer at checkout."
    page.current_window.resize_to(1440, 1100)
    screenshot "audit-leftovers/fulfilment_order_address_edited_1440"
    page.current_window.resize_to(390, 844)
    screenshot "audit-leftovers/fulfilment_order_address_edited_390"
  end
end
