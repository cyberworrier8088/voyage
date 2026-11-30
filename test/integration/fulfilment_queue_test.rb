# frozen_string_literal: true

require "test_helper"

class FulfilmentQueueTest < ActionDispatch::IntegrationTest
  setup do
    @item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun, stock: 50)
    @buyer = create_veteran(name: "Hornet")
    sign_in_as create_user(admin: true)
  end

  def order!(name, status:, region: "usa", at: Time.current)
    ShopOrder.create!(user: @buyer, shop_item: @item, item_name: name, quantity: 1, status: status, region: region,
                      unit_coins: 0, total_coins: 0, unit_gems: 0, total_gems: 0, created_at: at)
  end

  test "the queue opens on orders waiting to ship, oldest first, and filters by region" do
    order!("Newest waiting", status: :placed, at: 1.hour.ago)
    order!("Oldest waiting", status: :approved, at: 3.days.ago)
    order!("Canada waiting", status: :placed, region: "canada", at: 2.days.ago)
    order!("Already shipped", status: :fulfilled, at: 4.days.ago)
    order!("On hold", status: :on_hold, at: 5.days.ago)

    get fulfilment_root_path
    assert_select "nav[aria-label=Status] a[aria-current=page]", text: /To ship/
    positions = [ "Oldest waiting", "Canada waiting", "Newest waiting" ].map { response.body.index(it) }
    assert positions.all?, "every waiting order is listed"
    assert_equal positions.sort, positions, "oldest first"
    assert_select "td, .card", text: /Already shipped/, count: 0
    assert_select "a", text: "On hold", minimum: 1
    assert_select "td a", text: "On hold", count: 0

    get fulfilment_root_path(region: "canada")
    assert_select "td, .card", text: /Canada waiting/
    assert_select "td, .card", text: /Oldest waiting/, count: 0

    get fulfilment_root_path(status: "all")
    assert_select "td, .card", text: /Already shipped/
    assert_select "td, .card", text: /On hold/
    File.write(Rails.root.join("tmp/screenshots/fulfilment_queue.html"), response.body)
  end
end
