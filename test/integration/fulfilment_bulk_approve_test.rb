# frozen_string_literal: true

require "test_helper"

class FulfilmentBulkApproveTest < ActionDispatch::IntegrationTest
  setup do
    @fulfiller = create_user(role: :fulfiller)
    buyer = create_user
    item = ShopItem.create!(name: "Sticker sheet", tier: :micro, kind: :fun, stock: 5)
    @placed = order(buyer, item, status: :placed)
    @held = order(buyer, item, status: :on_hold)
    @fulfilled = order(buyer, item, status: :fulfilled)
  end

  test "a fulfiller approves several waiting orders at once and finished ones are skipped" do
    sign_in_as @fulfiller
    get fulfilment_root_path(status: "")
    assert_select "input[name='order_ids[]'][value=?]", @placed.id.to_s
    assert_select "[data-controller=bulk-select] input[data-bulk-select-target=all]"
    File.write(Rails.root.join("tmp/screenshots/fulfilment_bulk_approve.html"), response.body)

    post bulk_approve_fulfilment_orders_path, params: { order_ids: [ @placed.id, @held.id, @fulfilled.id ] }
    assert_redirected_to fulfilment_root_path
    assert_equal "Approved 2 orders. 1 skipped: only waiting or held orders can be approved.", flash[:notice]

    assert @placed.reload.approved?
    assert @held.reload.approved?
    assert @fulfilled.reload.fulfilled?
    assert_equal 2, AdminAction.where(actor: @fulfiller, action: "order.approved").count
  end

  test "nothing ticked is refused, and members can't bulk approve" do
    sign_in_as @fulfiller
    post bulk_approve_fulfilment_orders_path
    assert_equal "Tick at least one order.", flash[:alert]

    sign_in_as create_user
    post bulk_approve_fulfilment_orders_path, params: { order_ids: [ @placed.id ] }
    assert @placed.reload.placed?
  end

  private

  def order(user, item, **attrs)
    ShopOrder.create!(user: user, shop_item: item, item_name: item.name, quantity: 1, region: "usa",
                      unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0, **attrs)
  end
end
