# frozen_string_literal: true

require "test_helper"

class CampaignTest < ActiveSupport::TestCase
  def create_campaign(region_id: 1, **attrs)
    Campaign.create!({ region_id: region_id, title: "The Kiverian Road",
                       description: "A road with steps." }.merge(attrs))
  end

  def add_publishable_parts(campaign)
    campaign.steps.create!(position: 1, kind: :ship_project, descriptor: "Ship a project")
    campaign.steps.create!(position: 2, kind: :write_devlogs, requirement: 3, descriptor: "Write 3 devlogs")
    campaign.steps.create!(position: 3, kind: :ship_project, descriptor: "Ship another project")
    campaign.update!(badge_name: "Roadwalker", badge_glyph: "⚑")
    item = ShopItem.create!(name: "Road patch", status: :hidden)
    item.image.attach(screenshot_upload)
    item.save!
    campaign.update!(reward_item: item)
    campaign
  end

  test "one campaign per region" do
    create_campaign(region_id: 1)
    duplicate = Campaign.new(region_id: 1, title: "Again", description: "No.")
    assert_not duplicate.valid?
  end

  test "region must exist on the world map" do
    campaign = Campaign.new(region_id: 99, title: "Nowhere", description: "No.")
    assert_not campaign.valid?
  end

  test "publishing requires two ship steps, a badge and a pictured reward" do
    campaign = create_campaign

    assert_not campaign.publish!
    assert_not campaign.published?

    add_publishable_parts(campaign)
    assert campaign.reload.publish!
    assert campaign.published?
  end

  test "one ship step is not enough to publish" do
    campaign = create_campaign
    add_publishable_parts(campaign)
    campaign.steps.ship_project.last.destroy!

    assert_not campaign.reload.publish!
  end

  test "a step someone has worked on cannot be deleted" do
    campaign = add_publishable_parts(create_campaign)
    campaign.publish!
    user = create_user
    enrollment = CampaignEnrollment.start!(user: user, campaign: campaign)
    step = campaign.steps.first
    enrollment.step_actions.create!(campaign_step: step, kind: step.kind, subject: user)

    assert_not step.destroy
    assert step.reload.persisted?
  end

  test "badge_entry mirrors the admin-configured badge" do
    campaign = add_publishable_parts(create_campaign)
    entry = campaign.badge_entry

    assert_equal "campaign_#{campaign.id}", entry.key
    assert_equal "Roadwalker", entry.name
    assert_equal :common, entry.rarity
  end
end
