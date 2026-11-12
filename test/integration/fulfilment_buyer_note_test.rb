# frozen_string_literal: true

require "test_helper"

class FulfilmentBuyerNoteTest < ActionDispatch::IntegrationTest
  setup do
    @fulfiller = create_user(name: "Iselda", role: :fulfiller)
    @buyer = create_user(name: "Quirrel")
    item = ShopItem.create!(name: "Sticker Pack", tier: :micro, kind: :fun, stock: 5)
    @order = ShopOrder.create!(user: @buyer, shop_item: item, item_name: "Sticker Pack", quantity: 1,
                               status: :placed, region: "usa", unit_coins: 0, total_coins: 0,
                               unit_gems: 0, total_gems: 0)
    @order.fulfil!(actor: @fulfiller, note: "Ships Monday, tracking to follow")
  end

  test "a fulfiller adds tracking to a fulfilled order and the buyer is told" do
    sign_in_as @fulfiller
    get fulfilment_order_path(@order)
    assert_select "textarea[name='shop_order[external_note]']", text: /tracking to follow/

    patch buyer_note_fulfilment_order_path(@order),
          params: { shop_order: { external_note: "USPS 9400 1000 0000 0000 0000 00" } }
    assert_redirected_to fulfilment_order_path(@order)
    assert_equal "USPS 9400 1000 0000 0000 0000 00", @order.reload.external_note
    assert AdminAction.exists?(target: @order, action: "order.buyer_note_changed")
    bell = Notification.where(user: @buyer).order(:id).last
    assert_match "Sticker Pack", bell.title
    assert_equal "USPS 9400 1000 0000 0000 0000 00", bell.body

    sign_in_as @buyer
    get shop_order_path(@order)
    follow_redirect!
    assert_response :success
    assert_includes response.body, "USPS 9400 1000"
    File.write(Rails.root.join("tmp/screenshots/fulfilment_buyer_note.html"), response.body)
  end

  test "an overlong buyer note is refused with the length error" do
    sign_in_as @fulfiller
    patch buyer_note_fulfilment_order_path(@order), params: { shop_order: { external_note: "x" * 501 } }
    assert_match(/too long/, flash[:alert])
    assert_equal "Ships Monday, tracking to follow", @order.reload.external_note
  end

  test "the buyer note can't be changed before the order is fulfilled" do
    @order.update_columns(status: ShopOrder.statuses[:placed], external_note: nil)
    sign_in_as @fulfiller
    patch buyer_note_fulfilment_order_path(@order), params: { shop_order: { external_note: "sneaky" } }
    assert_nil @order.reload.external_note
  end
end
