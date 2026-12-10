# frozen_string_literal: true

require "test_helper"

class ShopCategoryTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(name: "Cornifer")
    sign_in_as(@user)

    @everywhere = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    @everywhere.shop_item_regions.create!(region: :usa, hours: 4)
    @everywhere.shop_item_regions.create!(region: :south_asia, hours: 4)

    @banned_in_south_asia = ShopItem.create!(name: "Contraband Needle", tier: :micro, kind: :fun)
    @banned_in_south_asia.shop_item_regions.create!(region: :usa, hours: 6)
    @banned_in_south_asia.shop_item_regions.create!(region: :south_asia, hours: 0,
                                               unavailable_reason: "BANNED — test")
  end

  test "a region that can buy it gets a card" do
    get shop_path(region: "usa")

    assert_select "a[href=?]", shop_item_path(@banned_in_south_asia, region: "usa")
    assert_select "#category-panel-fun li", 2
  end

  test "a region that cannot buy it gets no card and no gap" do
    get shop_path(region: "south_asia")

    assert_select "a[href=?]", shop_item_path(@banned_in_south_asia, region: "south_asia"), count: 0
    assert_select "#category-panel-fun li", 1
    assert_select ".shop-category li:empty", count: 0
  end

  test "the card quotes the region's own price" do
    @everywhere.shop_item_regions.find_by(region: :usa).update!(hours: 11)

    get shop_path(region: "usa")

    assert_select ".shop-card", text: /71 coins/
  end

  test "a gemmed item the user cannot afford does not offer Buy" do
    @everywhere.update!(gem_cost: 1)

    get shop_path(region: "usa")

    assert_select "#category-panel-fun .shop-card--gemmed .shop-price.key--wait", 1
    assert_select "#category-panel-fun .shop-card--gemmed .shop-price__buy", 0
  end
end
