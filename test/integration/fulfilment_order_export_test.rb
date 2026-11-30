# frozen_string_literal: true

require "test_helper"
require "csv"

class FulfilmentOrderExportTest < ActionDispatch::IntegrationTest
  setup do
    @fulfiller = create_user(role: :fulfiller, name: "Iselda")
    buyer = create_user(name: "Tiso", email: "tiso@example.com")
    item = ShopItem.create!(name: "Sticker sheet", tier: :micro, kind: :fun, stock: 5)
    @placed = order(buyer, item, status: :placed, region: "usa", shipping_address: "=HYPERLINK(\"http://x\")")
    @fulfilled = order(buyer, item, status: :fulfilled, region: "usa")
    @eu = order(buyer, item, status: :placed, region: "europe")
  end

  test "a fulfiller downloads the filtered queue as CSV, formulas neutralised, and it is logged" do
    sign_in_as @fulfiller
    get fulfilment_root_path(region: "usa")
    assert_select "a[href=?]", export_fulfilment_orders_path(region: "usa"), text: "Download CSV"

    get export_fulfilment_orders_path(region: "usa")
    assert_response :success
    assert_equal "text/csv", response.media_type
    File.write(Rails.root.join("tmp/screenshots/fulfilment_order_export.csv"), response.body)

    rows = CSV.parse(response.body, headers: true)
    assert_equal [ @placed.id.to_s ], rows.map { |row| row["Order"] }
    assert_equal "tiso@example.com", rows.first["Email"]
    assert_equal "'=HYPERLINK(\"http://x\")", rows.first["Address"]

    logged = AdminAction.find_by!(actor: @fulfiller, action: "orders.exported")
    assert_equal({ "region" => "usa" }, logged.details["filters"])
  end

  test "members can't download orders" do
    sign_in_as create_user
    get export_fulfilment_orders_path
    assert_not_equal "text/csv", response.media_type
  end

  private

  def order(user, item, **attrs)
    ShopOrder.create!(user: user, shop_item: item, item_name: item.name, quantity: 1,
                      unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0, **attrs)
  end
end
