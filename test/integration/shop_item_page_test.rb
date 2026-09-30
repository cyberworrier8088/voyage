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

  test "a hidden item is a 404 for a shopper and missing from the shop" do
    @item.update!(status: :hidden)
    sign_in_as create_user(name: "Cornifer")

    get shop_item_path(@item, region: "usa")
    assert_response :not_found

    get shop_path(region: "usa")
    assert_select "a[href^=?]", shop_item_path(@item), count: 0

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/shop_without_hidden_item.html"), response.body)
  end

  test "a fulfiller can still open a hidden item" do
    @item.update!(status: :hidden)
    sign_in_as create_user(name: "Cornifer", role: :fulfiller)

    get shop_item_path(@item, region: "usa")

    assert_response :ok
  end

  test "no stock says so on its own" do
    @item.update!(stock: 0)
    sign_in_as create_veteran(name: "Cornifer")

    get shop_item_path(@item, region: "usa")

    assert_select "p", text: /Out of stock/
    assert_select "p", text: /Not enough coins/, count: 0
  end

  test "a short balance says there are not enough coins" do
    sign_in_as create_user(name: "Cornifer") # no coins earned

    get shop_item_path(@item, region: "usa")

    assert_select "p", text: /Not enough coins\./
    assert_select "p", text: /Out of stock/, count: 0
  end

  test "both at once says both" do
    @item.update!(stock: 0)
    sign_in_as create_user(name: "Cornifer")

    get shop_item_path(@item, region: "usa")

    assert_select "p", text: /Out of stock/
    assert_select "p", text: /Not enough coins/
  end

  test "the picture is served as a resized webp, not the upload" do
    @item.image.attach(screenshot_upload)
    sign_in_as create_user(name: "Cornifer")

    get shop_item_path(@item, region: "usa")
    src = css_select("img[alt='Pocket Lantern']").first["src"]
    assert_match %r{/rails/active_storage/representations/}, src

    get src
    follow_redirect! while response.redirect?
    assert_equal "image/webp", response.media_type
    File.binwrite(Rails.root.join("tmp/screenshots/shop_item_card.webp"), response.body)
  end
end
