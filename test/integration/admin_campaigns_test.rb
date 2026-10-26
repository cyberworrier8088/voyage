# frozen_string_literal: true

require "test_helper"

class AdminCampaignsTest < ActionDispatch::IntegrationTest
  setup { sign_in_as create_user(admin: true) }

  test "non-admins get a 404" do
    sign_in_as create_user
    get admin_campaigns_path
    assert_response :not_found
  end

  test "creating a campaign with steps and merch through the form" do
    post admin_campaigns_path, params: {
      campaign: {
        region_id: 1, title: "The Kiverian Road", description: "A road.",
        gem_reward: 2, badge_name: "Roadwalker", badge_glyph: "⚑", badge_rarity: "rare",
        merch_name: "Road patch", merch_description: "A patch.", merch_image: screenshot_upload,
        steps_attributes: {
          "0" => { position: 1, kind: "ship_project", requirement: 1, descriptor: "Ship a project" },
          "1" => { position: 2, kind: "ship_project", requirement: 1, descriptor: "Ship another" },
          "2" => { position: "", kind: "", requirement: 1, descriptor: "" }
        }
      }
    }

    campaign = Campaign.sole
    assert_redirected_to admin_campaign_path(campaign)
    assert_equal 2, campaign.steps.count
    assert_equal "Road patch", campaign.reward_item.name
    assert campaign.reward_item.hidden?
    assert campaign.reward_item.image.attached?
    assert_not campaign.published?
  end

  test "paths and step rewards round-trip through the form, and publishing checks every path" do
    post admin_campaigns_path, params: {
      campaign: {
        region_id: 1, title: "The Kiverian Road", description: "A road.",
        gem_reward: 2, badge_name: "Roadwalker", badge_glyph: "⚑", badge_rarity: "rare",
        merch_name: "Road patch", merch_description: "A patch.", merch_image: screenshot_upload,
        paths_attributes: {
          "0" => { position: 1, name: "The low road", description: "Short." },
          "1" => { position: 2, name: "The high road" },
          "2" => { position: "", name: "", description: "" }
        },
        steps_attributes: {
          "0" => { position: 1, kind: "ship_project", requirement: 1, descriptor: "Ship a project",
                   coins: 3, prize: "profile_frame:brass" },
          "1" => { position: 2, kind: "ship_project", requirement: 1, descriptor: "Ship another" }
        }
      }
    }
    campaign = Campaign.sole
    assert_redirected_to admin_campaign_path(campaign)
    assert_equal [ "The low road", "The high road" ], campaign.paths.map(&:name)
    assert_equal 3, campaign.steps.first.coins
    assert_equal "Brass Ring frame", campaign.steps.first.prize_entry.name

    low, high = campaign.paths.to_a
    first, last = campaign.steps.to_a
    patch admin_campaign_path(campaign), params: {
      campaign: { steps_attributes: {
        "0" => { id: first.id, descriptor: first.descriptor, prize: "avatar_part:headwear/1" }
      } }
    }
    assert_response :unprocessable_entity
    assert_select "[role=alert]", text: /prize/i

    post publish_admin_campaign_path(campaign)
    assert_not campaign.reload.published?
    follow_redirect!
    assert_select ".toast-stack", text: /Every path needs at least one step/

    patch admin_campaign_path(campaign), params: {
      campaign: { steps_attributes: {
        "0" => { id: first.id, descriptor: first.descriptor, campaign_path_id: low.id },
        "1" => { id: last.id, descriptor: last.descriptor, campaign_path_id: high.id }
      } }
    }
    assert_redirected_to admin_campaign_path(campaign)

    post publish_admin_campaign_path(campaign)
    assert_not campaign.reload.published?
    follow_redirect!
    assert_select ".toast-stack", text: /at least two ship-a-project steps on every path/

    patch admin_campaign_path(campaign), params: {
      campaign: { paths_attributes: { "0" => { id: low.id, name: low.name, _destroy: "1" } } }
    }
    assert_response :unprocessable_entity
    assert_select "[role=alert]", text: /still has steps/
    assert low.reload.persisted?

    get edit_admin_campaign_path(campaign)
    assert_response :success
    assert_select "select[name*='campaign_path_id'] option[selected][value='#{low.id}']"
    assert_select "select[name*='[prize]'] optgroup[label='Profile frames'] option[selected][value='profile_frame:brass']"
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/admin_campaign_paths.html"), response.body)
  end

  test "the index lists every region and new opens the region's existing campaign" do
    campaign = Campaign.create!(region_id: 2, title: "The Climb", description: "Up.")

    get admin_campaigns_path
    assert_response :success
    WorldMap::STATES.each { |region| assert_select "h3", text: region["fullName"] }
    assert_select "a[href=?]", edit_admin_campaign_path(campaign)
    assert_select "a[href=?]", new_admin_campaign_path(region_id: 1)

    get new_admin_campaign_path(region_id: 2)
    assert_redirected_to edit_admin_campaign_path(campaign)

    get new_admin_campaign_path
    assert_redirected_to admin_campaigns_path
  end

  test "publish refuses an incomplete campaign and accepts a complete one" do
    campaign = Campaign.create!(region_id: 1, title: "The Road", description: "A road.")

    post publish_admin_campaign_path(campaign)
    assert_not campaign.reload.published?

    campaign.steps.create!(position: 1, kind: :ship_project, descriptor: "Ship")
    campaign.steps.create!(position: 2, kind: :ship_project, descriptor: "Ship again")
    campaign.update!(badge_name: "Roadwalker", badge_glyph: "⚑")
    item = ShopItem.create!(name: "Patch", status: :hidden)
    item.image.attach(screenshot_upload)
    item.save!
    campaign.update!(reward_item: item)

    post publish_admin_campaign_path(campaign)
    assert campaign.reload.published?

    post unpublish_admin_campaign_path(campaign)
    assert_not campaign.reload.published?
  end

  test "a campaign with enrollments cannot be destroyed" do
    campaign = Campaign.create!(region_id: 1, title: "The Road", description: "A road.")
    CampaignEnrollment.create!(campaign: campaign, user: create_user, status: :active,
                               started_at: Time.current)

    delete admin_campaign_path(campaign)
    assert campaign.reload.persisted?
  end
end
