# frozen_string_literal: true

require "test_helper"

class FulfilmentBulkFulfilTest < ActionDispatch::IntegrationTest
  setup do
    @fulfiller = create_user(role: :fulfiller)
    @buyer = create_user
    @item = ShopItem.create!(name: "Sticker sheet", tier: :micro, kind: :fun, stock: 5)
  end

  test "a fulfiller fulfils ticked approved orders and the rest are skipped" do
    approved = order(@buyer, status: :approved)
    placed = order(@buyer, status: :placed)
    fulfilled = order(@buyer, status: :fulfilled)
    own = order(@fulfiller, status: :approved)

    sign_in_as @fulfiller
    get fulfilment_root_path(status: "approved")
    assert_select "input[name='order_ids[]'][value=?]", approved.id.to_s
    assert_select "button[formaction=?]", bulk_fulfil_fulfilment_orders_path
    File.write(Rails.root.join("tmp/screenshots/fulfilment_bulk_fulfil.html"), response.body)

    post bulk_fulfil_fulfilment_orders_path, params: { order_ids: [ approved.id, placed.id, fulfilled.id, own.id ] }

    assert_redirected_to fulfilment_root_path
    assert_equal "Fulfilled 1 order. 3 skipped: only approved orders can be fulfilled, and never your own.",
                 flash[:notice]
    assert approved.reload.fulfilled?
    assert placed.reload.placed?
    assert own.reload.approved?
    assert_equal [ approved.id ], AdminAction.where(actor: @fulfiller, action: "order.fulfilled").pluck(:target_id)
    assert @buyer.notifications.exists?(kind: :delivery, subject: approved)
  end

  test "nothing ticked is refused, and members can't bulk fulfil" do
    approved = order(@buyer, status: :approved)

    sign_in_as @fulfiller
    post bulk_fulfil_fulfilment_orders_path
    assert_equal "Tick at least one order.", flash[:alert]

    sign_in_as create_user
    post bulk_fulfil_fulfilment_orders_path, params: { order_ids: [ approved.id ] }
    assert_response :not_found
    assert approved.reload.approved?
  end

  private

  def order(user, **attrs)
    ShopOrder.create!(user: user, shop_item: @item, item_name: @item.name, quantity: 1, region: "usa",
                      unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0, **attrs)
  end
end
