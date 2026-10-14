require "application_system_test_case"

class ShopDialogueTest < ApplicationSystemTestCase
  test "Annie stays quiet until the shopkeeper is clicked, then talks above her" do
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
    dock = find(".dock").rect
    assert_operator stage.x, :>=, book.x + book.width
    assert_operator book.y + book.height, :>=, dock.y - 32

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    within(".shop-stage") do
      assert_no_selector ".scene__box"
      assert_selector ".shop-stage__bubble"
      keeper = find(".shop-stage__keeper").rect
      assert_in_delta page.evaluate_script("document.documentElement.clientHeight"), keeper.y + keeper.height, 16
      assert_in_delta page.evaluate_script("document.documentElement.clientWidth"), keeper.x + keeper.width, 1
      page.save_screenshot(Rails.root.join("tmp/screenshots/shop_layout_quiet.png"))

      find("button[aria-label='Talk to the shopkeeper']").click
      assert_no_selector ".shop-stage__bubble"
      doll = find(".shop-stage__doll").rect
      assert_text "come on in"
      6.times { break if has_selector?(".choice", wait: 0.6); find(".scene__lines").click }
      choices = find(".scene__choices").rect
      assert_operator choices.y + choices.height, :<=, doll.y
      assert_operator find(".scene__box").rect.then { _1.y + _1.height }, :<=, choices.y
      page.save_screenshot(Rails.root.join("tmp/screenshots/shop_layout_choices.png"))
      click_button "What are coins?"
      6.times { break if has_text?("a few more secret places", wait: 0.6); find(".scene__lines").click }
      assert_text "a few more secret places"
    end

    page.save_screenshot(Rails.root.join("tmp/screenshots/shop_layout.png"))

    page.current_window.resize_to(390, 844)
    visit shop_path(region: "usa")
    assert_selector ".shop-stage .scene__box"
    assert_no_selector ".shop-stage__keeper"
    page.save_screenshot(Rails.root.join("tmp/screenshots/shop_layout_phone.png"))
  end
end
