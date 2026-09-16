# frozen_string_literal: true

require "test_helper"

class OrderProgressComponentTest < ViewComponent::TestCase
  setup do
    @user = create_user
    item = ShopItem.create!(name: "Trail cap", status: :hidden)
    @order = ShopOrder.create!(user: @user, shop_item: item, item_name: item.name,
                               quantity: 1, status: :placed, region: "usa",
                               unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0,
                               created_at: Time.zone.local(2026, 9, 1, 10))
  end

  test "a placed order shows the placed date and a pending step" do
    render_inline(OrderProgressComponent.new(order: @order))

    assert_selector "li", count: 2
    assert_text "Placed"
    assert_selector "time[datetime='#{@order.created_at.iso8601}']", text: /1 Sep 2026/
    assert_text "Awaiting fulfilment"
    assert_selector ".order-progress__glyph--pending"
  end

  test "a fulfilled order shows the fulfilled date and the shop's note" do
    @order.update!(status: :fulfilled, fulfilled_at: Time.zone.local(2026, 9, 5, 12),
                   external_note: "Ships Monday via USPS")
    render_inline(OrderProgressComponent.new(order: @order))

    assert_selector "li", count: 2
    assert_text "Fulfilled"
    assert_selector "time", text: /5 Sep 2026/
    assert_text "Note from the shop: Ships Monday via USPS"
    assert_no_text "Awaiting fulfilment"
  end

  test "a refunded order shows the refunded date" do
    @order.update!(status: :refunded, refunded_at: Time.zone.local(2026, 9, 7, 9))
    render_inline(OrderProgressComponent.new(order: @order))

    assert_text "Refunded"
    assert_selector "time", text: /7 Sep 2026/
    assert_no_text "Awaiting fulfilment"
  end
end
