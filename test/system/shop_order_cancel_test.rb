# frozen_string_literal: true

require "application_system_test_case"

class ShopOrderCancelSystemTest < ApplicationSystemTestCase
  test "a member cancels a waiting order from the inventory" do
    member = create_user(name: "Hornet")
    LedgerEntry.grant!(user: member, kind: :granted, coins: 50, reason: "Helped at the workshop.")
    item = ShopItem.create!(name: "Pocket Lantern", status: :hidden, stock: 4)
    order = ShopOrder.create!(user: member, shop_item: item, item_name: item.name, quantity: 1, region: "usa",
                              unit_coins: 30, total_coins: 30, unit_gems: 0, total_gems: 0)
    sign_in_as member

    visit shop_order_path(order)
    screenshot "shop_order_cancel_button"
    accept_confirm { click_on "Cancel order" }

    assert_text "Order ##{order.id} cancelled"
    assert_text "Cancelled by you"
    assert order.reload.cancelled?
    screenshot "shop_order_cancelled"
  end
end
