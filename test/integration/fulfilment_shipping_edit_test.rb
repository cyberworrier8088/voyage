# frozen_string_literal: true

require "test_helper"

class FulfilmentShippingEditTest < ActionDispatch::IntegrationTest
  setup do
    @fulfiller = create_user(role: :fulfiller)
    @buyer = create_user(name: "Quirrel")
    @item = ShopItem.create!(name: "Sticker sheet", tier: :micro, kind: :fun, stock: 5)
  end

  test "a fulfiller corrects the name and address on an open order, and it is logged" do
    order = order(status: :approved, shipping_name: "Quirel", shipping_address: "1 Old Road\nDirtmouth")

    sign_in_as @fulfiller
    get fulfilment_order_path(order)
    assert_select "input[name='shop_order[shipping_name]'][value=?]", "Quirel"

    patch shipping_fulfilment_order_path(order),
          params: { shop_order: { shipping_name: "Quirrel", shipping_address: "2 Lake Road\nBlue Lake" } }

    assert_redirected_to fulfilment_order_path(order)
    order.reload
    assert_equal "Quirrel", order.shipping_name
    assert_equal "2 Lake Road\nBlue Lake", order.shipping_address
    action = AdminAction.find_by!(actor: @fulfiller, target: order, action: "order.shipping_changed")
    assert_equal({ "from" => "Quirel", "to" => "Quirrel" }, action.details["shipping_name"])

    follow_redirect!
    assert_select "address", text: /2 Lake Road/
    File.write(Rails.root.join("tmp/screenshots/fulfilment_shipping_edit.html"), response.body)
  end

  test "an order placed before checkout stored an address starts from the buyer's name" do
    order = order(status: :placed, shipping_name: nil, shipping_address: nil)

    sign_in_as @fulfiller
    get fulfilment_order_path(order)

    assert_select "input[name='shop_order[shipping_name]'][value=?]", "Quirrel"
  end

  test "a closed order's address can't be changed, and a blank name or address is refused" do
    fulfilled = order(status: :fulfilled, fulfilled_at: Time.current, shipping_name: "Quirrel",
                      shipping_address: "1 Old Road")
    open = order(status: :placed, shipping_name: "Quirrel", shipping_address: "1 Old Road")

    sign_in_as @fulfiller
    get fulfilment_order_path(fulfilled)
    assert_select "input[name='shop_order[shipping_name]']", count: 0

    assert_no_difference -> { AdminAction.count } do
      patch shipping_fulfilment_order_path(fulfilled),
            params: { shop_order: { shipping_name: "Zote", shipping_address: "Elsewhere" } }
      assert flash[:alert].present?
      patch shipping_fulfilment_order_path(open),
            params: { shop_order: { shipping_name: " ", shipping_address: "Elsewhere" } }
      assert flash[:alert].present?
      patch shipping_fulfilment_order_path(open),
            params: { shop_order: { shipping_name: "Quirrel", shipping_address: " \r\n " } }
      assert flash[:alert].present?
    end

    assert_equal "1 Old Road", fulfilled.reload.shipping_address
    assert_equal "1 Old Road", open.reload.shipping_address
  end

  private

  def order(**attrs)
    ShopOrder.create!(user: @buyer, shop_item: @item, item_name: @item.name, quantity: 1, region: "usa",
                      unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0, **attrs)
  end
end
