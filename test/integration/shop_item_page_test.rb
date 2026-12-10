# frozen_string_literal: true

require "test_helper"

class ShopItemPageTest < ActionDispatch::IntegrationTest
  setup do
    @item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    @item.shop_item_regions.create!(region: :usa, hours: 4)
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

  test "the hour estimate uses the selected region's price" do
    @item.shop_item_regions.find_by!(region: :usa).update!(hours: 100)
    @item.shop_item_regions.create!(region: :canada, hours: 200)
    sign_in_as create_user(name: "Cornifer")

    get shop_item_path(@item, region: "usa")
    assert_response :ok
    assert_includes response.body, "About 97–100 hours of work."
    assert_not_includes response.body, "97–200"

    get shop_item_path(@item, region: "canada")
    assert_includes response.body, "About 193–200 hours of work."

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/shop_item_region_hour_estimate.html"), response.body)
  end

  test "a fulfiller can still open a hidden item" do
    @item.update!(status: :hidden)
    sign_in_as create_user(name: "Cornifer", role: :fulfiller)

    get shop_item_path(@item, region: "usa")

    assert_response :ok
  end
end
