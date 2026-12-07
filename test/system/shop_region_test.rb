# frozen_string_literal: true

require "application_system_test_case"

class ShopRegionSystemTest < ApplicationSystemTestCase
  test "with no country header a visitor's region comes from the browser timezone, with no select shown" do
    visit root_path
    within(first(".landing-ticket")) do
      fill_in "Your email", with: "stranger@example.com"
      click_button "Start your voyage"
    end
    assert_current_path onboarding_path(step: "character")
    assert_selector ".avatar-edit__button", visible: :all, wait: 10

    zone = evaluate_script("Intl.DateTimeFormat().resolvedOptions().timeZone")
    expected = ShopRegionGuess.zones[zone].to_s
    assert_equal expected, find("input[name='user[shop_region]']", visible: :all).value,
                 "timezone #{zone} should set #{expected.inspect}"
    assert_no_selector "select[name='user[shop_region]']", visible: :all
    play_until_ask
    screenshot("shop_region_claim")
  end

  test "a member with no address can check out the tutorial stickers" do
    stickers = create_tutorial_reward
    user = create_user(shop_region: "uk")
    create_tutorial_project(user)
    sign_in_as(user)

    visit shop_item_path(stickers, region: "uk")
    click_button "Purchase"
    assert_selector "#checkout[open]"
    assert_text "No shipping address is on file."
    screenshot("shop_region_no_address_checkout")

    within("#checkout") { click_button "Next" }
    assert_selector "#user_note"
  end

  private

  def play_until_ask
    assert_selector ".scene__lines", wait: 10
    12.times do
      break if has_selector?(".scene__ask:not([hidden])", wait: 1)

      find(".scene__lines").click
    end
    assert_selector ".scene__ask:not([hidden])"
  end
end
