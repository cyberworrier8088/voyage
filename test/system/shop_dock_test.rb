require "application_system_test_case"

class ShopDockTest < ApplicationSystemTestCase
  test "Marla waits behind her portrait until asked, and can be put away" do
    maker = create_veteran(name: "Cornifer", email: "cornifer@example.com", username: "cornifer")
    sign_in_as(maker)
    visit shop_path

    assert_selector ".shop-dock__launch[aria-expanded='false']"
    assert_selector ".shop-dock__alert", visible: :visible
    assert_no_selector "#shop_dock_panel", visible: :visible

    find(".shop-dock__launch").click
    assert_selector "#shop_dock_panel", visible: :visible
    assert_text "come on in"
    assert_no_selector ".shop-dock__launch", visible: :visible

    within("#shop_dock_panel") do
      6.times { break if has_selector?(".choice", wait: 0.6); find(".scene__lines").click }
      assert_selector ".choice", text: "Just browsing."
      click_button "What are coins worth?"
      6.times { break if has_text?("Your rank stays put", wait: 0.6); find(".scene__lines").click }
      assert_text "Your rank stays put"
      6.times { break if has_selector?(".choice.is-said", wait: 0.6); find(".scene__lines").click }
      assert_selector ".choice.is-said", text: "What are coins worth?"
      assert_selector ".choice", text: "Just browsing."
    end

    find(".shop-dock__close").click
    assert_no_selector "#shop_dock_panel", visible: :visible
    assert_selector ".shop-dock__launch[aria-expanded='false']"
    assert_no_selector ".shop-dock__alert", visible: :visible
  end
end
