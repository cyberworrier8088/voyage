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
    # The shop page has the same button, so wait for the item page before clicking.
    assert_selector "h1", text: "Pocket Lantern"
    click_on "Unsave Pocket Lantern"
    assert_button "Save Pocket Lantern"
    assert_empty @shopper.saved_shop_items.reload
    screenshot "shop_item_unsaved"
  end

  test "sorting by lowest price reorders items and keeps search working" do
    ShopItem.create!(name: "Pocket Telescope", tier: :small, featured: true).shop_item_regions.create!(region: :usa, hours: 20)
    ShopItem.create!(name: "Pocket Anchor", tier: :small).shop_item_regions.create!(region: :usa, hours: 2)
    page.current_window.resize_to(1440, 900)
    visit shop_path(region: "usa")
    within("#category-panel-all") { assert_selector "li.shop-slot:first-child[data-name='pocket telescope']" }

    select "Lowest price", from: "Sort"
    within "#category-panel-all" do
      assert_selector "li.shop-slot:first-child[data-name='pocket anchor']"
      assert_selector "li.shop-slot:last-child[data-name='pocket telescope']"
    end
    assert_current_path(/sort=price_asc/)
    visit current_url
    assert_select "Sort", selected: "Lowest price"
    within("#category-panel-all") { assert_selector "li.shop-slot:first-child[data-name='pocket anchor']" }
    screenshot "shop_sort_toolbar_1440"
    page.current_window.resize_to(MobileViewport::WIDTH, MobileViewport::HEIGHT)
    screenshot "shop_sort_toolbar_390"

    fill_in "Search the shop", with: "compa"
    within "#category-panel-all" do
      assert_text "Pocket Compass"
      assert_no_text "Pocket Anchor"
    end
    fill_in "Search the shop", with: "zzz"
    within("#category-panel-all") { assert_text "Nothing matches that search." }
  end
end
