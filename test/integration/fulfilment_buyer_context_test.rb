# frozen_string_literal: true

require "test_helper"

class FulfilmentBuyerContextTest < ActionDispatch::IntegrationTest
  setup do
    @item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun, stock: 5)
    @item.shop_item_regions.create!(region: :usa, hours: 1)
    @buyer = create_veteran(name: "Hornet", address_line_1: "1 Crossroads Way", country: "US")
  end

  def order_for(user, **attrs)
    ShopOrder.create!({ user: user, shop_item: @item, item_name: @item.name, quantity: 1, status: :placed,
                        region: "usa", unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0 }.merge(attrs))
  end

  test "the order page shows the buyer's ID, standing and earlier orders" do
    earlier = order_for(@buyer, status: :fulfilled)
    order_for(@buyer, status: :rejected)
    order = order_for(@buyer)
    @buyer.update_columns(suspended_at: Time.current, suspension_reason: "Alt account.")

    sign_in_as create_user(admin: true)
    get fulfilment_order_path(order)
    assert_response :success
    assert_select ".buyer-panel", text: /ID\s*Verified/
    assert_select ".buyer-panel", text: /The buyer's account is suspended\./
    assert_select ".buyer-panel", text: /2 earlier orders/
    assert_select ".buyer-panel a[href=?]", fulfilment_root_path(status: "all", user_id: @buyer.id)
    assert_select ".buyer-panel a[href=?]", fulfilment_order_path(earlier), count: 0
    File.write(Rails.root.join("tmp/screenshots/fulfilment_buyer_context.html"), response.body)
  end

  test "a buyer in good standing with no ID yet shows that plainly" do
    @buyer.update_columns(ysws_eligible: false, verification_status: "pending")
    order = order_for(@buyer, status: :awaiting_verification)

    sign_in_as create_user(admin: true)
    get fulfilment_order_path(order)
    assert_select ".buyer-panel", text: /ID\s*Pending/
    assert_select ".buyer-panel", text: /Standing\s*Good/
    assert_select ".buyer-panel", text: /First order/
  end
end
