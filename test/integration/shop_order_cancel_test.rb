# frozen_string_literal: true

require "test_helper"

class ShopOrderCancelTest < ActionDispatch::IntegrationTest
  setup do
    @member = create_user(name: "Hornet")
    @item = ShopItem.create!(name: "Pocket Lantern", status: :hidden, stock: 5)
    sign_in_as @member
  end

  def order!(status: :placed, user: @member)
    @item.update!(stock: @item.stock - 1)
    ShopOrder.create!(user: user, shop_item: @item, item_name: @item.name, quantity: 1, status: status, stock_taken: 1,
                      region: "usa", unit_coins: 30, total_coins: 30, unit_gems: 0, total_gems: 0)
  end

  test "a member cancels a waiting order and gets the coins and the stock back" do
    order = order!
    spent = @member.spent_coins

    get inventory_path
    assert_select "form[action=?]", cancel_shop_order_path(order)

    post cancel_shop_order_path(order)

    assert_redirected_to inventory_path(page: 1, anchor: "shop_order_#{order.id}")
    assert order.reload.cancelled?
    assert_not_nil order.cancelled_at
    assert_equal spent - 30, @member.reload.spent_coins
    assert_equal 5, @item.reload.stock
    follow_redirect!
    assert_select ".chip", text: "Cancelled"
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/shop_order_cancelled.html"), response.body)
  end

  test "an order already approved, held, fulfilled or someone else's can't be cancelled" do
    %i[approved on_hold fulfilled].each do |status|
      order = order!(status: status)
      post cancel_shop_order_path(order)
      assert_equal status.to_s, order.reload.status
    end

    get inventory_path
    assert_select "form[action$='/cancel']", count: 0

    theirs = order!(user: create_user)
    post cancel_shop_order_path(theirs)
    assert_response :not_found
    assert theirs.reload.placed?
  end

  test "an order waiting on ID verification can be cancelled" do
    order = order!(status: :awaiting_verification)
    post cancel_shop_order_path(order)
    assert order.reload.cancelled?
  end
end
