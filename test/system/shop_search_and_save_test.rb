# frozen_string_literal: true

require "application_system_test_case"

class ShopSearchAndSaveTest < ApplicationSystemTestCase
  setup do
    %w[Lantern Compass].each do |name|
      ShopItem.create!(name: "Pocket #{name}", tier: :small).shop_item_regions.create!(region: :usa, hours: 6)
    end
    @shopper = sign_in_as create_user(name: "Cornifer")
  end

  test "searching filters items and saving puts an item in the Saved tab" do
    visit shop_path(region: "usa")
    within("#category-panel-all") { assert_text "Pocket Lantern" }

    fill_in "Search the shop", with: "compa"
    within "#category-panel-all" do
      assert_no_text "Pocket Lantern"
      assert_text "Pocket Compass"
    end
    fill_in "Search the shop", with: "zzz"
    within("#category-panel-all") { assert_text "Nothing matches that search." }
    fill_in "Search the shop", with: "pocket"

    within("#category-panel-all") { click_on "Save Pocket Lantern" }
    within("#category-panel-all") { assert_button "Unsave Pocket Lantern" }
    click_on "Saved"
    within "#category-panel-saved" do
      assert_text "Pocket Lantern"
      assert_no_text "Pocket Compass"
    end
    screenshot "shop_saved_tab"

    within("#category-panel-saved") { click_link "Pocket Lantern" }
    click_on "Unsave Pocket Lantern"
    assert_button "Save Pocket Lantern"
    assert_empty @shopper.saved_shop_items.reload
    screenshot "shop_item_unsaved"
  end
end
