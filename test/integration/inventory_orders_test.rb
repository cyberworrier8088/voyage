# frozen_string_literal: true

require "test_helper"

class InventoryOrdersTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    @item = ShopItem.create!(name: "Trail cap", status: :hidden)
    @order = create_order(@user, created_at: Time.zone.local(2026, 9, 1, 10))
  end

  def create_order(user, **attrs)
    ShopOrder.create!({ user: user, shop_item: @item, item_name: @item.name, quantity: 1, status: :placed,
                        region: "usa", unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0 }.merge(attrs))
  end

  test "each order carries its progress and a copyable link in both layouts" do
    sign_in_as(@user)

    get inventory_path
    assert_response :success
    assert_select "##{dom_id(@order)} .order-progress", text: /Placed.*1 Sep 2026.*Awaiting fulfilment/m
    assert_select "##{dom_id(@order)} a[href=?]", shop_order_path(@order), text: "Order ##{@order.id}"
    assert_select "##{dom_id(@order)} [data-share-url-value=?]", shop_order_url(@order)
    assert_select "##{dom_id(@order)} button[data-action='share#copyLink']"
    assert_select "##{dom_id(@order)} a[href=?]", fulfilment_order_path(@order), count: 0

    get inventory_path(view: "gallery")
    assert_select "##{dom_id(@order)} .order-progress li", count: 2
    assert_select "##{dom_id(@order)} button[data-action='share#copyLink']"
  end

  test "a fulfiller gets a link through to the fulfilment view" do
    admin = create_user(admin: true)
    order = create_order(admin)
    sign_in_as(admin)

    get inventory_path
    assert_select "##{dom_id(order)} a[href=?]", fulfilment_order_path(order), text: /Fulfilment/
  end

  test "an order link lands on the inventory page that lists it" do
    sign_in_as(@user)

    get shop_order_path(@order)
    assert_redirected_to inventory_path(page: 1, anchor: dom_id(@order))

    Paged::DEFAULT_PER.times { |i| create_order(@user, created_at: Time.zone.local(2026, 9, 2) + i.minutes) }
    get shop_order_path(@order)
    assert_redirected_to inventory_path(page: 2, anchor: dom_id(@order))
  end

  test "someone else's order link is not found, unless you fulfil orders" do
    sign_in_as(create_user)
    get shop_order_path(@order)
    assert_response :not_found

    sign_in_as(create_user(admin: true))
    get shop_order_path(@order)
    assert_redirected_to fulfilment_order_path(@order)
  end
end
