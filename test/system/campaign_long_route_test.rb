# frozen_string_literal: true

require "application_system_test_case"

class CampaignLongRouteSystemTest < ApplicationSystemTestCase
  setup do
    @campaign = Campaign.create!(region_id: 1, title: "Gone fishing", description: "A long campaign.",
                                 badge_name: "Dune Walker", badge_glyph: "⚑", gem_reward: 1)
    kinds = %i[follow_user comment_on_profile leave_guestbook_sticker like_devlog save_shop_item catch_fish
               write_devlogs ship_project follow_project comment_on_project ship_project]
    kinds.each_with_index do |kind, index|
      @campaign.steps.create!(position: index + 1, kind: kind, descriptor: CampaignStep::KIND_LABELS.fetch(kind.to_s))
    end
    prize_item = ShopItem.create!(name: "Acrylic standee", status: :campaign_only,
                                  description: "A full-colour acrylic standee of the island.")
    @campaign.steps.create!(position: 12, kind: :prize, prize: "avatar_part:headwear/27", prize_item: prize_item)
    @campaign.update!(reward_item: prize_item)
    prize_item.update!(image_url: ShopItem::UNPICTURED)
    assert @campaign.publish!, @campaign.errors.full_messages.to_sentence

    @user = create_user(username: "longroute")
    CampaignEnrollment.start!(user: @user, campaign: @campaign)
  end

  test "a long route wraps and prizes explain themselves on hover" do
    page.driver.browser.manage.window.resize_to(1400, 1000)
    sign_in_as @user
    visit "/map/1"

    assert_selector ".campaign-route__stop", count: 13
    find(".campaign-route__stop--prize").click
    prize = find(".campaign-scene__prize", text: "Fish hat", visible: true)
    assert_selector ".campaign-scene__thumb--avatar .avatar-maker__layer", minimum: 3
    assert_text "Voyager avatar item, not shipped"
    prize.hover
    assert_selector ".campaign-scene__about", text: "accessory", visible: true

    find(".campaign-scene__reward-head").hover
    assert_selector ".campaign-scene__reward-head .campaign-scene__about", text: "acrylic standee", visible: true
    assert_selector ".campaign-scene__picture[src*='no-image']"
    assert_selector ".campaign-scene__reward .campaign-scene__prize-tag", text: "Physical item, shipped to you"
    assert_selector ".campaign-scene__prize", text: /Acrylic standee\s+Physical item, shipped to you/
    screenshot "campaign_long_route_desktop"

    page.driver.browser.manage.window.resize_to(390, 844)
    visit "/map/1"
    assert_selector ".campaign-route__stop", count: 13
    screenshot "campaign_long_route_mobile"
  end
end
