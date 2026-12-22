# frozen_string_literal: true

require "test_helper"

class CheckoutSavedAddressesTest < ActionDispatch::IntegrationTest
  setup do
    @item = ShopItem.create!(name: "Pocket Lantern", kind: :fun)
    @item.shop_item_regions.create!(region: :south_asia, hours: 1)
    @item.shop_item_regions.create!(region: :usa, hours: 1)
    @buyer = create_veteran(name: "Ada", address_first_name: "Ada", address_last_name: "Lovelace",
                            address_line_1: "1 Main Street", city: "Pune", country: "IN",
                            hca_access_token: "test-token")
    @addresses = [
      { id: "addr!home", first_name: "Ada", last_name: "Lovelace", line_1: "1 Main Street",
        city: "Pune", country: "IN", primary: true },
      { id: "addr!school", first_name: "Ada", last_name: "Lovelace", line_1: "2 School Road",
        city: "Mumbai", country: "IN", primary: false },
      { id: "addr!gift", first_name: "Grace", last_name: "Hopper", line_1: "4 Park Lane",
        city: "Pune", country: "IN", primary: false },
      { id: "addr!usa", first_name: "Ada", last_name: "Lovelace", line_1: "3 Lake Road",
        city: "Springfield", country: "US", primary: false }
    ]
    stub_hca_me({ id: @buyer.hca_id, addresses: @addresses })
    sign_in_as @buyer
  end

  test "a buyer can ship to a saved address without changing their primary address" do
    me_url = "#{Rails.application.config.hack_club_auth.base_url}/api/v1/me"
    assert_requested :get, me_url, times: 1 # Sign-in loads the profile.
    get shop_item_path(@item, region: "south_asia")
    assert_requested :get, me_url, times: 1
    assert_select "select[name=shipping_address_id]", count: 0
    assert_select "[data-checkout-addresses-url-value]"

    get checkout_addresses_shop_item_path(@item, region: "south_asia")
    assert_equal "no-store", response.headers["Cache-Control"]
    assert_select "select[name=shipping_address_id] option", text: "2 School Road, Mumbai, IN"
    assert_select "select[name=shipping_address_id] option", text: "4 Park Lane, Pune, IN (Grace Hopper)"
    assert_select "select[name=shipping_address_id] option", text: /3 Lake Road/, count: 0

    post shop_orders_path, params: { item_id: @item.id, region: "south_asia", quantity: 1,
                                     shipping_address_id: "addr!school" }
    order = @buyer.shop_orders.sole
    assert_equal "Ada Lovelace", order.shipping_name
    assert_equal "2 School Road\nMumbai\nIN", order.shipping_address
    assert_equal "1 Main Street", @buyer.reload.address_line_1
  end

  test "an unknown address or an address outside the selected region cannot be used" do
    %w[addr!someone_else addr!usa].each do |id|
      assert_no_difference -> { @buyer.shop_orders.count } do
        post shop_orders_path, params: { item_id: @item.id, region: "south_asia", quantity: 1,
                                         shipping_address_id: id }
      end
      assert_match(/shipping address/i, flash[:alert])
    end
  end

  test "a saved address must still be available when the order is placed" do
    stub_hca_me(status: 401)
    assert_no_difference -> { @buyer.shop_orders.count } do
      post shop_orders_path, params: { item_id: @item.id, region: "south_asia", quantity: 1,
                                       shipping_address_id: "addr!school" }
    end
    assert_match(/shipping address/i, flash[:alert])
  end

  test "addresses from a different identity are never shown or accepted" do
    stub_hca_me({ id: "ident!someone_else", addresses: @addresses })
    get checkout_addresses_shop_item_path(@item, region: "south_asia")
    assert_select "select[name=shipping_address_id]", count: 0

    assert_no_difference -> { @buyer.shop_orders.count } do
      post shop_orders_path, params: { item_id: @item.id, region: "south_asia", quantity: 1,
                                       shipping_address_id: "addr!school" }
    end
    assert_match(/shipping address/i, flash[:alert])
  end

  test "a saved address in another shop region keeps the existing review hold" do
    get checkout_addresses_shop_item_path(@item, region: "usa")
    assert_select "select[name=shipping_address_id] option", text: /3 Lake Road/
    post shop_orders_path, params: { item_id: @item.id, region: "usa", quantity: 1,
                                     shipping_address_id: "addr!usa" }
    order = @buyer.shop_orders.sole
    assert_equal "3 Lake Road\nSpringfield\nUS", order.shipping_address
    assert_equal ShopOrder::CROSS_REGION, order.hold_reason
  end

  test "checkout still works with the primary address when Auth does not share addresses" do
    stub_hca_me(status: 403)
    get checkout_addresses_shop_item_path(@item, region: "south_asia")
    assert_select "select[name=shipping_address_id]", count: 0
    post shop_orders_path, params: { item_id: @item.id, region: "south_asia", quantity: 1 }
    assert_includes @buyer.shop_orders.sole.shipping_address, "1 Main Street"
  end

  test "tutorial stickers keep their existing address flow" do
    stickers = create_tutorial_reward
    assert_no_difference -> { @buyer.shop_orders.count } do
      order = ShopOrder.place(user: @buyer, item: stickers, region: "south_asia", quantity: 1,
                              shipping_address_id: "addr!school")
      assert_match(/Tutorial stickers/, order.errors.full_messages.to_sentence)
    end
  end
end
