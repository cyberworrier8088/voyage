# frozen_string_literal: true

require "application_system_test_case"

class CheckoutSavedAddressesSystemTest < ApplicationSystemTestCase
  test "the buyer chooses a saved shipping address at checkout" do
    item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    item.shop_item_regions.create!(region: :south_asia, hours: 1)
    buyer = create_veteran(name: "Ada", address_first_name: "Ada", address_last_name: "Lovelace",
                           address_line_1: "1 Main Street", city: "Pune", country: "IN",
                           hca_access_token: "test-token")
    stub_hca_me({ id: buyer.hca_id, addresses: [
      { id: "addr!home", line_1: "1 Main Street", city: "Pune", country: "IN", primary: true },
      { id: "addr!school", first_name: "Ada", last_name: "Lovelace", line_1: "2 School Road",
        city: "Mumbai", country: "IN", primary: false }
    ] })

    sign_in_as buyer
    visit shop_item_path(item, region: "south_asia")
    click_on "Purchase"
    select "2 School Road, Mumbai, IN", from: "Ship to"
    screenshot "checkout_saved_address"
    click_on "Ship here"
    click_on "Next"
    check "terms"
    fill_in "region_confirm", with: ShopItemRegion::LABELS.fetch("south_asia")
    click_on "Place order"
    assert_text "placed"
    assert_equal "2 School Road\nMumbai\nIN", buyer.shop_orders.sole.shipping_address
    assert_equal "1 Main Street", buyer.reload.address_line_1
  end
end
