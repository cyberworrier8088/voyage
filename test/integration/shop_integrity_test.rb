# frozen_string_literal: true

require "test_helper"

# Ways an order could reach approval it shouldn't: a held order from a buyer with no verified ID or a restricted
# account, and a fulfiller approving their own order.
class ShopIntegrityTest < ActionDispatch::IntegrationTest
  setup do
    @item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun, stock: 5)
    @item.shop_item_regions.create!(region: :usa, hours: 1)
    @fulfiller = create_user(role: :fulfiller, name: "Iselda")
  end

  def order_for(buyer, status:)
    ShopOrder.create!(user: buyer, shop_item: @item, item_name: @item.name, quantity: 1, status: status,
                      region: "usa", unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0)
  end

  test "placing and cancelling orders in a loop stops after ten tries a minute" do
    @item.update!(stock: nil)
    buyer = sign_in_as create_veteran(name: "Sly", address_line_1: "5 Dirtmouth Row", country: "US")

    10.times do
      post shop_orders_path, params: { item_id: @item.id, region: "usa", quantity: 1 }
      post cancel_shop_order_path(buyer.shop_orders.last)
    end
    assert_no_difference -> { buyer.shop_orders.count } do
      post shop_orders_path, params: { item_id: @item.id, region: "usa", quantity: 1 }
    end
    assert_match(/too fast/, flash[:alert])
    follow_redirect!
    File.write(Rails.root.join("tmp/screenshots/shop_order_throttled.html"), response.body)
  end

  test "a held order from a buyer without a verified ID or with a restricted account can't be approved" do
    unverified = order_for(create_user(ysws_eligible: false, verification_status: "pending"), status: :on_hold)
    restricted = order_for(create_veteran, status: :on_hold)
    restricted.user.update_columns(suspended_at: Time.current)
    sign_in_as @fulfiller

    post approve_fulfilment_order_path(unverified)
    assert unverified.reload.on_hold?
    post bulk_approve_fulfilment_orders_path, params: { order_ids: [ restricted.id ] }
    assert restricted.reload.on_hold?

    get fulfilment_order_path(unverified)
    File.write(Rails.root.join("tmp/screenshots/held_order_unverified.html"), response.body)
  end

  test "an item with two options takes exactly one value for each" do
    colour = @item.shop_item_options.create!(name: "Colour", position: 0)
    blue, red = %w[Blue Red].map { colour.shop_option_values.create!(label: it) }
    size = @item.shop_item_options.create!(name: "Size", position: 1)
    small = size.shop_option_values.create!(label: "S")
    buyer = sign_in_as create_veteran(name: "Cornifer", address_line_1: "1 Crossroads Way", country: "US")

    get shop_item_path(@item, region: "usa")
    File.write(Rails.root.join("tmp/screenshots/shop_item_two_options.html"), response.body)
    assert_select "input[type=radio][name=?]", "option_value_ids[#{colour.id}]", count: 2
    assert_select "input[type=radio][name=?]", "option_value_ids[#{size.id}]", count: 1

    place = ->(ids) { post shop_orders_path, params: { item_id: @item.id, region: "usa", quantity: 1, option_value_ids: ids } }

    assert_no_difference -> { buyer.shop_orders.count } do
      place.call({ colour.id => blue.id })
      place.call([ blue.id, red.id, small.id ])
    end

    assert_difference -> { buyer.shop_orders.count }, 1 do
      place.call({ colour.id => blue.id, size.id => small.id })
    end
    assert_equal %w[Blue S], buyer.shop_orders.last.option_values
  end

  test "a note at the textarea's 500-character limit with line breaks places the order" do
    buyer = sign_in_as create_veteran(name: "Elderbug", address_line_1: "3 Dirtmouth Row", country: "US")
    note = Array.new(3) { "x" * 166 }.join("\r\n")
    assert_equal 500, note.gsub("\r\n", "\n").length

    assert_difference -> { buyer.shop_orders.count }, 1 do
      post shop_orders_path, params: { item_id: @item.id, region: "usa", quantity: 1, user_note: note }
    end
    assert_equal note.gsub("\r\n", "\n"), buyer.shop_orders.last.user_note
  end

  test "an order from a country no region covers is held for an admin to check" do
    buyer = sign_in_as create_veteran(name: "Quirrel", address_line_1: "4 Lake Road", country: "Iceland")

    assert_difference -> { buyer.shop_orders.count }, 1 do
      post shop_orders_path, params: { item_id: @item.id, region: "usa", quantity: 1 }
    end
    order = buyer.shop_orders.last
    assert order.on_hold?
    assert_match(/Iceland/, order.hold_reason)

    sign_in_as @fulfiller
    get fulfilment_order_path(order)
    File.write(Rails.root.join("tmp/screenshots/held_order_unknown_country.html"), response.body)
    assert_includes response.body, "Iceland"

    post release_fulfilment_order_path(order)
    assert order.reload.placed?
  end

  test "closing an order only puts back the stock it took" do
    buyer = sign_in_as create_veteran(name: "Myla", address_line_1: "2 Mine Path", country: "US")
    post shop_orders_path, params: { item_id: @item.id, region: "usa", quantity: 2 }
    bought = buyer.shop_orders.last
    reward = ShopOrder.place_reward!(user: buyer, item: @item, user_note: nil, admin_note: "Prize")
    assert_equal 3, @item.reload.stock

    sign_in_as @fulfiller
    post reject_fulfilment_order_path(reward), params: { shop_order: { external_note: "Out of these." } }
    assert reward.reload.rejected?
    assert_equal 3, @item.reload.stock

    post reject_fulfilment_order_path(bought), params: { shop_order: { external_note: "Out of these." } }
    assert bought.reload.rejected?
    assert_equal 5, @item.reload.stock
    post refund_fulfilment_order_path(bought), params: { shop_order: { external_note: "Out of these." } }
    assert_equal 5, @item.reload.stock
  end

  test "a fulfiller can't act on their own order" do
    @fulfiller.update_columns(verification_status: "verified")
    own = order_for(@fulfiller, status: :placed)
    sign_in_as @fulfiller

    post approve_fulfilment_order_path(own)
    assert own.reload.placed?
    assert_match(/your own order/, flash[:alert])
    post bulk_approve_fulfilment_orders_path, params: { order_ids: [ own.id ] }
    assert own.reload.placed?
    post fulfil_fulfilment_order_path(own)
    assert own.reload.placed?
  end
end
