# frozen_string_literal: true

require "test_helper"

class CheckoutAddressTest < ActionDispatch::IntegrationTest
  setup do
    @item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    @item.shop_item_regions.create!(region: :usa, hours: 1)
  end

  test "sign-in takes the name on the primary address from /api/v1/me and checkout shows it" do
    buyer = create_veteran(name: "Cornifer", address_line_1: "1 Crossroads Way", country: "US")
    stub_hca_me({ addresses: [ { first_name: "Old", last_name: "Place", primary: false },
                               { first_name: "Corrin", last_name: "Mapwright", primary: true } ] })

    sign_in_as buyer
    get shop_item_path(@item, region: "usa")

    assert_equal "Corrin Mapwright", buyer.reload.shipping_name
    assert_select ".plate--sunken", text: /Corrin Mapwright\s+1 Crossroads Way/

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/checkout_address_name.html"), response.body)
  end

  test "a failing /api/v1/me still signs in and keeps the name already stored" do
    buyer = create_veteran(name: "Cornifer", address_first_name: "Corrin", address_last_name: "Mapwright")
    stub_hca_me(status: 500)

    sign_in_as buyer

    assert_response :success
    assert_equal "Corrin Mapwright", buyer.reload.shipping_name
  end

  test "without an address on file the checkout can't get past the address step" do
    sign_in_as create_veteran(name: "Cornifer")

    get shop_item_path(@item, region: "usa")

    assert_select "p", text: /no shipping address on your Hack Club Auth account/
    assert_select "button", text: "Ship here", count: 0

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/checkout_without_address.html"), response.body)
  end

  test "a home-region order with no address on file is refused" do
    buyer = sign_in_as create_veteran(name: "Cornifer")

    post shop_orders_path, params: { item_id: @item.id, region: "usa", quantity: 1 }

    assert_empty buyer.shop_orders
    assert_match(/no shipping address/, flash[:alert])
  end

  test "an order outside the home region ships to the address typed at checkout, not the one on file" do
    @item.shop_item_regions.create!(region: :india, hours: 1)
    buyer = create_veteran(name: "Cornifer", address_line_1: "1 Crossroads Way", country: "US")
    sign_in_as buyer

    get shop_item_path(@item, region: "india")
    assert_select "textarea[name=shipping_address][required]"
    assert_select "div", text: /Orders from the India shop only ship to addresses in India/

    post shop_orders_path, params: { item_id: @item.id, region: "india", quantity: 1 }
    assert_empty buyer.shop_orders
    assert_match(/Add a shipping address in India/, flash[:alert])

    post shop_orders_path, params: { item_id: @item.id, region: "india", quantity: 1,
                                     shipping_address: "12 Lotus Road\nMumbai 400001", user_note: "Ring the bell" }
    order = buyer.shop_orders.sole
    assert_equal "12 Lotus Road\nMumbai 400001", order.shipping_address

    sign_in_as create_user(name: "Iselda", role: :fulfiller)
    get fulfilment_order_path(order)

    assert_select "address", text: /Cornifer.*12 Lotus Road.*Mumbai 400001/m
    assert_select "p", text: /Typed by the buyer at checkout/
    assert_select "address", text: /1 Crossroads Way/, count: 0

    File.write(Rails.root.join("tmp/screenshots/fulfilment_outside_home_region.html"), response.body)
  end
end
