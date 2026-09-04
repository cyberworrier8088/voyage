# frozen_string_literal: true

require "test_helper"

class CampaignEnrollmentTest < ActiveSupport::TestCase
  def publishable_campaign(**attrs) = create_published_campaign(**attrs)

  test "starting an unpublished campaign is refused" do
    campaign = publishable_campaign
    campaign.unpublish!

    enrollment = CampaignEnrollment.start!(user: create_user, campaign: campaign)
    assert_not enrollment.persisted?
    assert enrollment.errors.any?
  end

  test "starting a second campaign parks the first with its progress kept" do
    user = create_user
    first = publishable_campaign(region_id: 1)
    second = publishable_campaign(region_id: 2, title: "The Fiverlisian Way")

    a = CampaignEnrollment.start!(user: user, campaign: first)
    step = first.steps.first
    a.step_actions.create!(campaign_step: step, kind: step.kind, subject: create_project)

    b = CampaignEnrollment.start!(user: user, campaign: second)
    assert b.active?
    assert a.reload.parked?
    assert_equal 1, a.step_actions.count

    # Switching back resumes, same row, progress intact.
    again = CampaignEnrollment.start!(user: user, campaign: first)
    assert_equal a.id, again.id
    assert again.active?
    assert b.reload.parked?
  end

  test "a beaten campaign cannot be restarted" do
    user = create_user
    campaign = publishable_campaign
    enrollment = CampaignEnrollment.start!(user: user, campaign: campaign)
    enrollment.update!(status: :completed, completed_at: Time.current)

    again = CampaignEnrollment.start!(user: user, campaign: campaign)
    assert again.errors.any?
    assert again.reload.completed?
  end

  test "current step is the first without a completion, surviving reorders" do
    user = create_user
    campaign = publishable_campaign
    enrollment = CampaignEnrollment.start!(user: user, campaign: campaign)
    first, second = campaign.steps.to_a

    assert_equal first, enrollment.current_step

    enrollment.step_completions.create!(campaign_step: first)
    assert_equal second, enrollment.reload.current_step

    # An admin inserts a step between the two: it becomes the current one.
    second.update!(position: 3)
    inserted = campaign.steps.create!(position: 2, kind: :write_devlogs, descriptor: "Write a devlog")
    assert_equal inserted, enrollment.reload.current_step
  end
end
