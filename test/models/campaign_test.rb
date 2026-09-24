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
end
