# frozen_string_literal: true

require "test_helper"

# The till page for one item: what a shopper is told when they cannot buy it,
# and the one control only an admin sees.
class ShopItemPageTest < ActionDispatch::IntegrationTest
  setup do
    @item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    @item.shop_item_regions.create!(region: :usa, hours: 4) # 26 coins
  end

  # --- The edit button -------------------------------------------------------

  test "an admin gets a way through to the catalogue row" do
    sign_in_as create_user(admin: true)

    get shop_item_path(@item, region: "usa")

    assert_select "a[href=?]", edit_admin_shop_item_path(@item), text: "Edit this item"
  end

  test "a shopper does not" do
    sign_in_as create_user(name: "Cornifer")

    get shop_item_path(@item, region: "usa")

    assert_select "a[href=?]", edit_admin_shop_item_path(@item), count: 0
  end

  # --- Why they cannot buy one ----------------------------------------------
  #
  # Out of stock is the shop's problem and a short balance is the shopper's, so
  # the page says which rather than "coins or stock".

  test "no stock says so on its own" do
    @item.update!(stock: 0)
    # A veteran, so the purse covers the price and stock is the one problem:
    # every blocker that applies is said, and this test wants just this one.
    sign_in_as create_veteran(name: "Cornifer")

    get shop_item_path(@item, region: "usa")

    assert_select "p", text: /Out of stock/
    assert_select "p", text: /Not enough coins/, count: 0
  end

  test "a short balance says what it costs and what they have" do
    sign_in_as create_user(name: "Cornifer") # no coins earned

    get shop_item_path(@item, region: "usa")

    assert_select "p", text: /Not enough coins: this costs 26 coins and you have 0 coins/
    assert_select "p", text: /Out of stock/, count: 0
  end

  test "both at once says both" do
    @item.update!(stock: 0)
    sign_in_as create_user(name: "Cornifer")

    get shop_item_path(@item, region: "usa")

    assert_select "p", text: /Out of stock/
    assert_select "p", text: /Not enough coins/
  end
end
