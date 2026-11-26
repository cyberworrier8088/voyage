# frozen_string_literal: true

require "application_system_test_case"

class AppPolishSystemTest < ApplicationSystemTestCase
  test "the shop says how many coins or gems are missing" do
    costly = ShopItem.create!(name: "Great Lantern", tier: :micro, kind: :fun, stock: 5)
    costly.shop_item_regions.create!(region: :usa, hours: 500)
    gemmed = ShopItem.create!(name: "Crystal Lamp", tier: :micro, kind: :fun, stock: 5, gem_cost: 3)
    gemmed.shop_item_regions.create!(region: :usa, hours: 1)
    buyer = sign_in_as create_veteran(address_line_1: "1 Crossroads Way", country: "US", verification_status: "verified")

    visit shop_path(region: "usa")
    assert_text "#{costly.price_in('usa') - buyer.spendable_coins} short"
    screenshot "app-polish/shop-short"

    visit shop_item_path(gemmed, region: "usa")
    assert_text "You need 3 more gems."
    screenshot "app-polish/item-gems-short"
  end

  test "checkout opens the new order in the inventory" do
    item = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun, stock: 5)
    item.shop_item_regions.create!(region: :usa, hours: 1)
    buyer = sign_in_as create_veteran(address_line_1: "1 Crossroads Way", country: "US", verification_status: "verified")

    visit shop_item_path(item, region: "usa")
    click_on "Purchase"
    click_on "Ship here"
    click_on "Next" unless has_button?("Place order", wait: 1)
    check "terms"
    fill_in "region_confirm", with: "USA"
    click_on "Place order"

    assert_text "placed. Pocket Lantern ships once it's fulfilled."
    assert_selector "#shop_order_#{buyer.shop_orders.last.id}", visible: :visible
    screenshot "app-polish/order-placed"
  end

  test "a rejection template survives a reload and can't be sent unedited" do
    project = create_shipped_project(title: "Tide Clock")
    sign_in_as create_reviewer
    template = ReviewDecision::REJECTION_TEMPLATES.fetch("no_readme")[:text]

    visit review_project_path(project)
    select "Reject", from: "review_kind"
    click_on "No README"
    assert_field "review_decision[message]", with: template

    visit review_project_path(project)
    assert_field "review_decision[message]", with: template

    select "Reject", from: "review_kind"
    click_on "Reject"
    click_on "Send"
    assert_text "Add what this member needs to change before you send this rejection."
    assert project.reload.submitted?
    screenshot "app-polish/review-template-refused"

    stored = "Object.keys(sessionStorage).filter((key) => key.startsWith('voyage:review:')).length"
    assert_equal 1, evaluate_script(stored)
    fill_in "review_decision[message]", with: "#{template} The repo has only a LICENSE file."
    click_on "Reject"
    click_on "Send and open next"
    assert_text "Nothing else is waiting."
    assert project.reload.rejected?
    assert_equal 0, evaluate_script(stored)
  end

  test "a phone shows the example projects with their descriptions" do
    page.current_window.resize_to(375, 800)
    visit root_path
    page.execute_script("document.querySelector('.landing-showcase').scrollIntoView({ block: 'center' })")

    within ".landing-showcase" do
      assert_text "Specter"
      assert_text "A game where a knight tries to escape a haunted cave while chased by his own ghost."
    end
    screenshot "app-polish/landing-examples-375"

    page.current_window.resize_to(768, 900)
    screenshot "app-polish/landing-examples-768"

    page.current_window.resize_to(1280, 900)
    page.execute_script("document.querySelector('.landing-showcase').scrollIntoView({ block: 'center' })")
    screenshot "app-polish/landing-examples-1280"
  end

  test "dismissing the disconnect question keeps the account connected" do
    member = sign_in_as connected_user

    visit settings_path(tab: "profile")
    message = dismiss_confirm { click_on "Disconnect", match: :first }

    assert_match(/\ADisconnect (Hackatime|Lapse|Slack)\?/, message)
    assert member.reload.hackatime_connected?
  end
end
