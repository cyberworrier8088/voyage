# frozen_string_literal: true

require "test_helper"

class FulfilmentHoldTest < ActionDispatch::IntegrationTest
  setup do
    @item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun, stock: 5)
    @item.shop_item_regions.create!(region: :usa, hours: 1)
    @buyer = create_veteran(name: "Hornet", address_line_1: "1 Crossroads Way", country: "US")
    @order = ShopOrder.create!(user: @buyer, shop_item: @item, item_name: @item.name, quantity: 1, status: :placed,
                               region: "usa", unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0)
    @fulfiller = create_user(admin: true, name: "Iselda")
    sign_in_as @fulfiller
  end

  test "a fulfiller holds an order with a written reason that only staff see" do
    get fulfilment_order_path(@order)
    assert_select "form[action=?] textarea[name=reason][required]", hold_fulfilment_order_path(@order)

    post hold_fulfilment_order_path(@order), params: { reason: "  " }
    assert @order.reload.placed?
    assert_match(/reason/i, flash[:alert])

    post hold_fulfilment_order_path(@order), params: { reason: "Address looks like a reshipper." }
    assert @order.reload.on_hold?
    assert_equal "Address looks like a reshipper.", @order.hold_reason
    assert_equal({ "reason" => "Address looks like a reshipper." },
                 AdminAction.where(target: @order, action: "order.held").sole.details)

    get fulfilment_order_path(@order)
    assert_select "p", text: /Held by Iselda: Address looks like a reshipper\./
    File.write(Rails.root.join("tmp/screenshots/fulfilment_order_held.html"), response.body)

    sign_in_as @buyer
    get inventory_path
    assert_no_match(/reshipper/, response.body)
  end
end
