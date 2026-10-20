# frozen_string_literal: true

require "application_system_test_case"

class ShopOrderStatusTest < ApplicationSystemTestCase
  setup do
    item = ShopItem.create!(name: "Pocket Lantern", status: :hidden)
    @buyer = create_user(name: "Cornifer", address_line_1: "1 Crossroads Way", phone: "+1 802 555 0142")
    @order = ShopOrder.create!(user: @buyer, shop_item: item, item_name: item.name, quantity: 1, status: :placed,
                               region: "usa", unit_coins: 60, total_coins: 60, unit_gems: 1, total_gems: 1)
  end

  test "refunding from the fulfilment page refunds rather than fulfils" do
    sign_in_as create_user(name: "Iselda", role: :fulfiller)
    visit fulfilment_order_path(@order)

    accept_confirm { click_on "Refund" }
    assert_text "Refunded."

    assert @order.reload.refunded?
    assert_nil @order.fulfilled_at
    screenshot "fulfilment_order_refunded"
  end

  test "a fulfiller copies the address, fulfils, and moves to the next waiting order" do
    later = ShopOrder.create!(user: create_user(name: "Quirrel"), shop_item: @order.shop_item, item_name: "Pocket Lantern",
                              quantity: 1, status: :placed, region: "usa", unit_coins: 60, total_coins: 60,
                              unit_gems: 0, total_gems: 0)
    sign_in_as create_user(name: "Iselda", role: :fulfiller)
    visit fulfilment_order_path(@order)

    assert_selector "address", text: "1 Crossroads Way"
    click_on "Copy address"
    assert_text "Address copied"
    click_on "Copy phone"
    assert_text "Phone copied"
    screenshot "fulfilment_order_placed"

    click_on "Mark fulfilled"
    assert_text "Marked fulfilled."
    assert_text "Next waiting: Pocket Lantern for Quirrel"
    screenshot "fulfilment_order_fulfilled"

    click_on "Next order →"
    assert_current_path fulfilment_order_path(later)
    assert_button "Mark fulfilled"
  end

  test "an order link opens the orders tab with that order in view" do
    sign_in_as @buyer
    visit shop_order_path(@order)

    assert_selector "#inventory-panel-orders", visible: true
    assert_selector "##{ActionView::RecordIdentifier.dom_id(@order)}", visible: true
    assert_selector "#inventory-tab-orders[aria-selected=true]"
    within ".order-line__cost" do
      assert_selector "img[src*='icons/coin']"
      assert_selector "img[src*='icons/gem']"
      assert_text "60"
      assert_text "1"
    end
    screenshot "inventory_order_link"
  end
end
