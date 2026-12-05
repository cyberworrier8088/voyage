# frozen_string_literal: true

require "application_system_test_case"

class AddressRefreshSystemTest < ApplicationSystemTestCase
  ADDRESS = { "street_address" => "1 Crossroads Way", "locality" => "Dirtmouth", "region" => "CA",
              "postal_code" => "90001", "country" => "US" }.freeze

  # The sign-in request is rejected without a real authenticity token.
  setup { ActionController::Base.allow_forgery_protection = true }
  teardown { ActionController::Base.allow_forgery_protection = false }

  test "the Refresh address button in the checkout dialog brings the member back with their address" do
    item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    item.shop_item_regions.create!(region: :usa, hours: 1)
    buyer = create_veteran(name: "Cornifer", username: "cornifer")
    LedgerEntry.grant!(user: buyer, kind: :approved, coins: ShopItem.coins_for_hours(10))
    stub_hca_me
    sign_in_as buyer
    visit shop_item_path(item, region: "usa")
    find(".checkout-opener button").click
    assert_selector "dialog[open]", text: "No shipping address is on file."

    OmniAuth.config.mock_auth[:hack_club] = OmniAuth::AuthHash.new(
      provider: "hack_club", uid: buyer.hca_id, info: { email: buyer.email, name: buyer.name },
      extra: { raw_info: { "email" => buyer.email, "name" => buyer.name, "address" => ADDRESS } }
    )
    click_button "Refresh address"

    assert_text "Shipping address updated."
    assert_current_path shop_item_path(item, region: "usa")
    find(".checkout-opener button").click
    assert_selector "dialog[open]", text: "1 Crossroads Way"
    assert_selector "dialog[open] button", text: "Refresh address"
    screenshot "address-refresh/after-refresh"
  end
end
