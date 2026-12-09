# frozen_string_literal: true

require "application_system_test_case"

class ShopNoImageSystemTest < ApplicationSystemTestCase
  test "an item without a picture shows the no-image placeholder in the shop and on its page" do
    item = ShopItem.create!(name: "College credit (4 credit hours)", kind: :grant, tier: :grant, featured: true)
    item.shop_item_regions.create!(region: :usa, hours: 62)
    sign_in_as(create_user(shop_region: "usa"))

    visit shop_path(region: "usa")
    within(".shop-card", text: item.name) do
      assert_selector ".shop-card__empty", text: "No image found"
      assert_selector "img[src*='/shop/no-image.webp']"
    end
    screenshot("shop_no_image_card")

    visit shop_item_path(item, region: "usa")
    assert_text "No image found"
    assert_selector "img[src*='/shop/no-image.webp']"
    screenshot("shop_no_image_item")
  end
end
