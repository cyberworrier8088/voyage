# frozen_string_literal: true

require "application_system_test_case"

class ShopItemHistoryTest < ApplicationSystemTestCase
  test "an admin edits an item and reads the change on its History page" do
    item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun, stock: 5)
    item.shop_item_regions.create!(region: :usa, hours: 4)
    sign_in_as create_user(admin: true, name: "Elderbug")

    visit edit_admin_shop_item_path(item)
    fill_in "Name", with: "Pocket Lantern Mk II"
    click_on "Save item"
    assert_text "Pocket Lantern Mk II"

    visit edit_admin_shop_item_path(item)
    click_on "History"
    assert_text "Pocket Lantern Mk II history"
    assert_text "Pocket Lantern Mk II", minimum: 2
    screenshot "staff-recovery/history"
  end
end
