# frozen_string_literal: true

require "application_system_test_case"

class AdminFormsTest < ApplicationSystemTestCase
  setup { sign_in_as create_user(name: "Elderbug", admin: true) }

  test "saving an announcement keeps it" do
    announcement = Announcement.create!(title: "Old news", body: "Hello.", published: false)
    visit edit_admin_announcement_path(announcement)

    fill_in "Heading", with: "New news"
    click_on "Save announcement"

    assert_text "New news"
    assert_equal "New news", announcement.reload.title
    screenshot "admin_forms/announcement_saved"
  end

  test "an edit page links back to its record, not the admin root" do
    maker = create_user(name: "Quirrel")
    visit edit_admin_user_path(maker)

    click_on "Quirrel"

    assert_current_path admin_user_path(maker)
    click_on "Users"
    assert_current_path admin_users_path
  end

  test "leaving an edited form asks first, saving does not" do
    maker = create_user(name: "Quirrel")
    visit edit_admin_user_path(maker)
    fill_in "Name", with: "Quirrel the Wanderer"
    assert_text "Unsaved changes"

    dismiss_confirm("Leave without saving your changes?") { click_on "Quirrel", match: :first }
    assert_current_path edit_admin_user_path(maker)

    click_on "Save user"
    assert_current_path admin_user_path(maker)
    assert_equal "Quirrel the Wanderer", maker.reload.name
  end

  test "sources, options and values are added with buttons" do
    item = ShopItem.create!(name: "Sticker sheet", kind: :fun)
    ShopItemRegion::LABELS.each_key { |region| item.shop_item_regions.create!(region: region, hours: 2) }
    visit edit_admin_shop_item_path(item)

    assert_no_field "Vendor"
    click_on "Add source"
    fill_in "Vendor", with: "Sticker Mule"
    fill_in "Link", with: "https://stickermule.com/sheet"

    click_on "Add option"
    fill_in "Option", with: "Finish"
    fill_in "Value", with: "Matte"
    click_on "Add value"
    all(:field, "Value").last.fill_in(with: "Glossy")

    uncheck "USA"
    fill_in "Reason unavailable in USA", with: "No vendor ships there"
    assert_no_field "Hours for USA"
    screenshot "admin_forms/item_rows_added"

    click_on "Save item"

    assert_text "Item updated."
    assert_equal [ "Sticker Mule" ], item.shop_item_sources.pluck(:vendor)
    assert_equal %w[Matte Glossy], item.shop_item_options.sole.shop_option_values.map(&:label)
    assert_equal "No vendor ships there", item.reload.region_row("usa").unavailable_reason
  end
end
