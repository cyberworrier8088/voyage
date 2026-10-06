# frozen_string_literal: true

require "application_system_test_case"

class HomePrizesTest < ApplicationSystemTestCase
  test "each prize on the home page shows the hours it takes across regions" do
    ranged = ShopItem.create!(name: "Drawing tablet", status: :active)
    ranged.image.attach(screenshot_upload)
    ranged.shop_item_regions.create!(region: :usa, hours: 4)
    ranged.shop_item_regions.create!(region: :india, hours: 9)

    flat = ShopItem.create!(name: "Sticker sheet", status: :active)
    flat.image.attach(screenshot_upload)
    flat.shop_item_regions.create!(region: :usa, hours: 1)

    visit root_path

    assert_selector ".landing-reel__card", text: /Drawing tablet\s*~4–9 hours/
    assert_selector ".landing-reel__card", text: /Sticker sheet\s*~1 hour\b/
    card = find(".landing-reel__card", text: "Drawing tablet", match: :first)
    execute_script("arguments[0].scrollIntoView({ block: 'center', behavior: 'instant' })", card)
    screenshot "home-prizes-hours"
  end
end
