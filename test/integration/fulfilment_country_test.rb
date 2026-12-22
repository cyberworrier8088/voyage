# frozen_string_literal: true

require "test_helper"
require "csv"

class FulfilmentCountryTest < ActionDispatch::IntegrationTest
  setup do
    @item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun, stock: 50)
    @buyer = create_veteran(name: "Hornet")
    sign_in_as create_user(role: :fulfiller)
    order!("Springfield order", "1 Analytical Way\nSpringfield, IL, 62701\nUnited States")
    order!("Toronto order", "5 Maple Road\nToronto, ON, M5V 2T6\nCanada")
    order!("London order", "9 Done Road\nLondon, SW1A 1AA\nUnited Kingdom")
    order!("Typed order", nil)
  end

  def order!(name, shipping_address)
    ShopOrder.create!(user: @buyer, shop_item: @item, item_name: name, quantity: 1, status: :placed, region: "usa",
                      unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0, shipping_address: shipping_address)
  end

  test "the queue shows each order's country and filters by it, ignoring case" do
    get fulfilment_root_path
    assert_select "th", text: "Country"
    assert_select "td[data-label=Country]", text: "United States"
    assert_select "td[data-label=Country]", text: "Canada"
    assert_select "td[data-label=Country]", text: "United Kingdom"
    assert_select "td[data-label=Country]", text: "—"
    assert_select "details:not([open]) summary", text: "Open advanced filters"
    assert_select "details:not([open]) input[name=country][placeholder=?]", "Every country"
    assert_select "details a", text: "Download mailing CSV"
    File.write(Rails.root.join("tmp/screenshots/fulfilment_country.html"), response.body)

    get fulfilment_root_path(country: "CANADA")
    assert_select "td, .card", text: /Toronto order/
    assert_select "td, .card", text: /Springfield order/, count: 0
    assert_select "td, .card", text: /London order/, count: 0
    assert_select "details[open] input[name=country][value=?]", "CANADA"

    get fulfilment_root_path(status: "", country: "canada")
    assert_select "a[href=?]", fulfilment_root_path(status: "all", country: "canada"), text: "All"

    get export_fulfilment_orders_path(country: "united kingdom")
    rows = CSV.parse(response.body, headers: true)
    assert_equal [ "London order" ], rows.map { it["Item"] }
  end
end
