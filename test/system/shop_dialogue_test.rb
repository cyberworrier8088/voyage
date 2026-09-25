require "application_system_test_case"

class ShopDialogueTest < ApplicationSystemTestCase
  test "Marla talks below the shop grid, leaving the right side for the backdrop" do
    maker = create_veteran(name: "Cornifer", email: "cornifer@example.com", username: "cornifer")
    %w[Stickers Keycap Hoodie Mug Poster Pin Notebook Lamp Plush].each_with_index do |name, i|
      item = ShopItem.create!(name: name, tier: :micro, kind: :fun, stock: 10)
      item.shop_item_regions.create!(region: :usa, hours: i + 1)
    end
    sign_in_as(maker)
    page.current_window.resize_to(1440, 900)
    visit shop_path(region: "usa")

    book = find(".shop-screen__top").rect
    stage = find(".shop-stage").rect
    assert_operator stage.y, :>=, book.y + book.height
    assert_in_delta book.x, stage.x, 1
    assert_operator book.x + book.width, :<, 1440 * 0.85

    within(".shop-stage") do
      assert_text "come on in"
      6.times { break if has_selector?(".choice", wait: 0.6); find(".scene__lines").click }
      FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
      page.save_screenshot(Rails.root.join("tmp/screenshots/shop_layout_choices.png"))
      click_button "What are coins?"
      6.times { break if has_text?("a few more secret places", wait: 0.6); find(".scene__lines").click }
      assert_text "a few more secret places"
    end

    page.save_screenshot(Rails.root.join("tmp/screenshots/shop_layout.png"))

    page.current_window.resize_to(390, 844)
    page.save_screenshot(Rails.root.join("tmp/screenshots/shop_layout_phone.png"))
  end
end
