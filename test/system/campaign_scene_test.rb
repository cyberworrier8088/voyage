# frozen_string_literal: true

require "application_system_test_case"

class CampaignSceneSystemTest < ApplicationSystemTestCase
  setup do
    @campaign = Campaign.create!(region_id: 1, title: "Merino Fields", description: "Pick a trade among the sheep.",
                                 npc_name: "Fenn", lore: "Shearing season's close! Choose the trade that suits you!",
                                 lore_finish: "The whole valley's talking about you!",
                                 badge_name: "Wool Walker", badge_glyph: "W")
    @campaign.npc_portrait.attach(screenshot_upload)
    @shepherd = @campaign.paths.create!(name: "Shepherd", position: 1, description: "A good flock goes both ways!")
    @weaver = @campaign.paths.create!(name: "Weaver", position: 2, npc_name: "Odile",
                                      description: "Leave a small mark wherever you go!")
    socks = campaign_item("Wool socks")
    @campaign.steps.create!(position: 1, kind: :ship_project, descriptor: "Ship a project",
                            lore_after: "Your ship is the freshest thing at market!")
    @campaign.steps.create!(position: 2, kind: :ship_project, descriptor: "Ship for Fenn", path: @shepherd,
                            lore_after: "A farmer waves back at you.")
    @campaign.steps.create!(position: 3, kind: :prize, path: @shepherd, prize_item: socks,
                            lore_after: "Annie passes you a pair of warm socks. For the road!")
    @campaign.steps.create!(position: 4, kind: :ship_project, descriptor: "Ship for Odile", path: @weaver,
                            lore_after: "Odile weaves your work into a banner.")
    @campaign.steps.create!(position: 5, kind: :prize, path: @weaver, coins: 5)
    @campaign.steps.create!(position: 6, kind: :ship_project, descriptor: "Ship at the market")
    @campaign.update!(reward_item: campaign_item("Merino beanie"))
    assert @campaign.publish!, @campaign.errors.full_messages.to_sentence

    @user = create_user(username: "bramric")
  end

  teardown do
    page.driver.browser.manage.window.resize_to(1400, 1100)
  end

  test "a member meets the NPC, picks a path in the dialogue, replays a finished step and finishes" do
    page.driver.browser.manage.window.resize_to(1280, 800)
    sign_in_as @user
    visit "/map/1"

    within(".map-panel__card") do
      assert_selector ".campaign-scene__speaker", text: "Fenn"
      assert_selector ".campaign-scene__portrait"
      assert_selector ".campaign-scene__line", text: "Shearing season's close!"
      assert_text "Pick a trade among the sheep."
      assert_selector ".campaign-route__stop", minimum: 4
      assert_text "Merino beanie"
    end
    screenshot "campaign_scene_before_start"
    click_on "Start campaign"

    create_released_project(user: @user)
    visit "/map/1"
    within(".map-panel__card") do
      assert_selector ".campaign-scene__line", text: "Your ship is the freshest thing at market!"
      assert_selector ".campaign-fork__reply", count: 2
      assert_selector ".campaign-fork__reply", text: "Wool socks"
      screenshot "campaign_scene_fork"

      find(".campaign-fork__reply", text: "Weaver").click
      assert_selector ".campaign-scene__speaker", text: "Odile"
      assert_selector ".campaign-scene__line", text: "Leave a small mark wherever you go!"
      screenshot "campaign_scene_fork_preview"
      click_button "Pick", exact: true
    end
    assert_equal @weaver, @user.campaign_enrollments.sole.reload.path

    within(".map-panel__card") do
      assert_selector ".campaign-scene__card", text: "Ship for Odile"
      assert_no_text "Ship for Fenn"

      find(".campaign-route__stop[aria-label^='Step 1']").click
      assert_selector ".campaign-scene__line", text: "Your ship is the freshest thing at market!"
      assert_selector ".campaign-scene__card", text: "Done"
      screenshot "campaign_scene_replay"
      find(".campaign-route__stop[aria-label^='Step 1']").click
      assert_selector ".campaign-scene__card", text: "Ship for Odile"
    end

    2.times { create_released_project(user: @user) }
    enrollment = @user.campaign_enrollments.sole.reload
    assert enrollment.completed?
    visit "/map/1"
    within(".map-panel__card") do
      assert_selector ".campaign-scene__line", text: "The whole valley's talking about you!"
      assert_button "Claim Merino beanie"
    end
    screenshot "campaign_scene_finished"
  end

  test "a line types out the first time it's shown and appears whole after that" do
    page.driver.browser.manage.window.resize_to(1280, 800)
    sign_in_as @user
    visit "/map/1"
    stage = ".map-panel:not([hidden]) .campaign-scene__stage:not([hidden])"
    assert_selector "#{stage}[data-typing]"
    assert_operator find("#{stage} .campaign-scene__line").text.length, :<, @campaign.lore.length
    find("#{stage} .campaign-scene__box").click
    assert_no_selector "#{stage}[data-typing]"
    assert_selector "#{stage} .campaign-scene__line", exact_text: @campaign.lore

    visit "/map/1"
    assert_selector "#{stage} .campaign-scene__line", exact_text: @campaign.lore
    assert_no_selector "#{stage}[data-typing]", wait: 0.5
  end

  test "an item prize waits in the panel with the line of the step that gave it" do
    page.driver.browser.manage.window.resize_to(1280, 800)
    enrollment = CampaignEnrollment.start!(user: @user, campaign: @campaign)
    create_released_project(user: @user)
    assert enrollment.reload.choose_path!(@shepherd)
    create_released_project(user: @user)
    sign_in_as @user
    visit "/map/1"

    within(".map-panel__card") do
      assert_selector ".campaign-scene__line", text: "Annie passes you a pair of warm socks."
      assert_button "Claim"
      assert_selector ".campaign-scene__card", text: "Ship at the market"
    end
    screenshot "campaign_scene_item_prize"
  end

  test "a paused member sees the title and description and can open the step they stopped on" do
    page.driver.browser.manage.window.resize_to(1280, 800)
    enrollment = CampaignEnrollment.start!(user: @user, campaign: @campaign)
    enrollment.update!(status: :parked)
    sign_in_as @user
    visit "/map/1"

    within(".map-panel__card") do
      assert_selector ".campaign-scene__description b", text: "Merino Fields."
      assert_button "Resume campaign"
      find(".campaign-route__stop[aria-label^='Step 1']").click
      assert_selector ".campaign-scene__card", text: "Ship a project"
    end
  end

  test "a campaign that ends on its paths counts the longest path, and a path portrait shows without a path NPC name" do
    page.driver.browser.manage.window.resize_to(1280, 800)
    ending = Campaign.create!(region_id: 2, title: "Mount Blair", description: "Climb.", npc_name: "Hale",
                              badge_name: "Climber", badge_glyph: "C")
    short = ending.paths.create!(name: "North Face", position: 1)
    long = ending.paths.create!(name: "Old Mine Road", position: 2, description: "Mind the carts!")
    long.npc_portrait.attach(screenshot_upload)
    ending.steps.create!(position: 1, kind: :ship_project, descriptor: "Ship a project", lore_after: "Up we go!")
    ending.steps.create!(position: 2, kind: :ship_project, descriptor: "Ship north", path: short)
    ending.steps.create!(position: 3, kind: :ship_project, descriptor: "Ship in the mine", path: long)
    ending.steps.create!(position: 4, kind: :write_devlogs, descriptor: "Log the mine", path: long)
    ending.update!(reward_item: campaign_item("Rope"))
    assert ending.publish!, ending.errors.full_messages.to_sentence
    CampaignEnrollment.create!(user: @user, campaign: @campaign, started_at: 1.day.ago, status: :completed)
    CampaignEnrollment.start!(user: @user, campaign: ending)
    create_released_project(user: @user)
    finisher = create_user(username: "tiso")
    CampaignEnrollment.create!(user: finisher, campaign: @campaign, started_at: 1.day.ago, status: :completed)
    @campaign.update_column(:reward_item_id, nil)
    sign_in_as @user

    visit "/map/2"
    within(".map-panel:not([hidden]) .map-panel__card") do
      assert_selector ".campaign-route__caption", text: "Step 2 of 3"
      find(".campaign-fork__reply", text: "Old Mine Road").click
      assert_selector ".campaign-scene__speaker", text: "Hale"
      assert_selector ".campaign-scene__stage:not([hidden]) .campaign-scene__portrait"
    end

    visit "/map/1"
    within(".map-panel:not([hidden]) .map-panel__card") do
      assert_no_selector ".campaign-route__caption"
      assert_text "1 voyager has beaten this campaign!"
    end
  end

  test "on a short laptop window the cards scroll on their own and the route stays in view" do
    page.driver.browser.manage.window.resize_to(1280, 720)
    sign_in_as @user
    visit "/map/1"
    panel = ".map-panel:not([hidden])"
    assert_selector "#{panel} .campaign-scene__line"
    scroll = ->(selector, prop) { page.evaluate_script("document.querySelector('#{panel} #{selector}').#{prop}") }

    assert_operator scroll.(".campaign-scene", "scrollHeight"), :<=, scroll.(".campaign-scene", "clientHeight") + 1
    assert_operator scroll.(".campaign-scene__cards", "scrollHeight"), :>, scroll.(".campaign-scene__cards", "clientHeight")
    page.execute_script("document.querySelector('#{panel} .campaign-scene__cards').scrollTop = 9999")
    assert_operator find("#{panel} .campaign-route__stop", match: :first).rect.y, :>=, find("#{panel} .map-panel__head").rect.y
    screenshot "campaign_scene_short_laptop"
  end

  test "the scene fits a phone at every stage and the replies are thumb-sized" do
    page.driver.browser.manage.window.resize_to(390, 844)
    sign_in_as @user
    visit "/map/1"
    assert_selector ".campaign-scene__speaker", text: "Fenn"
    assert_no_sideways_scroll
    start = find(".map-panel:not([hidden]) .campaign-scene__cards").rect
    assert_operator find(".map-panel:not([hidden]) .campaign-scene__reward").rect.y, :>, start.y + start.height - 1,
                    "the reward sits under the Start button on a phone"
    screenshot "campaign_scene_phone_before_start"

    CampaignEnrollment.start!(user: @user, campaign: @campaign)
    create_released_project(user: @user)
    visit "/map/1"
    page.execute_script("document.querySelector('.map-panel:not([hidden]) .campaign-fork').scrollIntoView({ block: 'center' })")
    all(".campaign-fork__reply").each { |reply| assert_operator reply.rect.height, :>=, 44 }
    assert_no_sideways_scroll
    screenshot "campaign_scene_phone_fork"
  end

  test "a long linear campaign keeps every stop on screen" do
    long = Campaign.create!(region_id: 2, title: "Mount Blair", description: "A long climb.", npc_name: "Hale",
                            badge_name: "Climber", badge_glyph: "C")
    15.times do |n|
      long.steps.create!(position: n + 1, kind: n.even? ? :ship_project : :write_devlogs, descriptor: "Climb #{n + 1}")
    end
    long.update!(reward_item: campaign_item("Climbing rope"))
    assert long.publish!, long.errors.full_messages.to_sentence
    CampaignEnrollment.create!(user: @user, campaign: @campaign, started_at: 1.day.ago, status: :completed)
    sign_in_as @user

    [ [ 1280, 800 ], [ 390, 844 ] ].each do |width, height|
      page.driver.browser.manage.window.resize_to(width, height)
      visit "/map/2"
      stops = all(".map-panel:not([hidden]) .campaign-route__stop", minimum: 15)
      route = find(".map-panel:not([hidden]) .campaign-route").rect
      stops.each { |stop| assert_operator stop.rect.x + stop.rect.width, :<=, route.x + route.width + 1 }
      assert_no_sideways_scroll
      screenshot "campaign_scene_long_#{width}"
    end
  end

  private

  def campaign_item(name)
    item = ShopItem.new(name: name, status: :campaign_only)
    item.image.attach(screenshot_upload)
    item.save!
    item
  end

  def assert_no_sideways_scroll
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=,
                    page.evaluate_script("window.innerWidth"), "the page scrolls sideways"
  end
end
