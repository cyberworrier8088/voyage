# frozen_string_literal: true

require "test_helper"

class ShopItemPageTest < ActionDispatch::IntegrationTest
  setup do
    @item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    @item.shop_item_regions.create!(region: :usa, hours: 4)
  end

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

  test "no stock says so on its own" do
    @item.update!(stock: 0)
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
