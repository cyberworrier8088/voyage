# frozen_string_literal: true

require "test_helper"

class CampaignsProgressTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  def dm_texts_from
    already = enqueued_jobs.size
    yield
    enqueued_jobs.drop(already)
                 .select { |job| job["job_class"] == "SlackDmJob" }
                 .map { |job| job["arguments"].first["text"] }
  end

  # Two ship steps around a three-devlog step, so both counting and
  # distinctness are exercised.
  def three_step_campaign(region_id: 1)
    campaign = create_published_campaign(region_id: region_id)
    campaign.steps.second.update!(position: 3)
    campaign.steps.create!(position: 2, kind: :write_devlogs, requirement: 3,
                           descriptor: "Write three devlogs", lore_after: "The road bends.")
    campaign.reload
  end

  test "a matching act completes the step and says what's next" do
    campaign = three_step_campaign
    user = create_user
    enrollment = CampaignEnrollment.start!(user: user, campaign: campaign)

    texts = dm_texts_from do
      Campaigns::Progress.record!(user: user, kind: :ship_project, subject: create_project(user: user))
    end

    assert enrollment.reload.done?(campaign.steps.first)
    assert_equal campaign.steps.second, enrollment.current_step
    assert_includes texts.sole, "Ship a project"
    assert_includes texts.sole, "Write three devlogs"
  end

  test "an act of the wrong kind, or while parked, accrues nothing" do
    campaign = three_step_campaign
    user = create_user
    CampaignEnrollment.start!(user: user, campaign: campaign)

    Campaigns::Progress.record!(user: user, kind: :write_devlogs, subject: create_project(user: user))
    assert_equal 0, CampaignStepAction.count

    other = create_published_campaign(region_id: 2, title: "The Fiverlisian Way")
    CampaignEnrollment.start!(user: user, campaign: other)
    Campaigns::Progress.record!(user: user, kind: :ship_project, subject: create_project(user: user))

    # The act landed on the newly active campaign, not the parked one.
    assert_equal 1, CampaignStepAction.count
    assert_equal other, CampaignStepAction.sole.campaign_enrollment.campaign
  end

  test "the same subject counts once per campaign" do
    campaign = three_step_campaign
    user = create_user
    enrollment = CampaignEnrollment.start!(user: user, campaign: campaign)
    project = create_project(user: user)

    Campaigns::Progress.record!(user: user, kind: :ship_project, subject: project)
    Campaigns::Progress.record!(user: user, kind: :ship_project, subject: project)

    assert_equal 1, enrollment.step_actions.count
  end

  test "a counted step needs its full requirement" do
    campaign = three_step_campaign
    user = create_user
    enrollment = CampaignEnrollment.start!(user: user, campaign: campaign)
    Campaigns::Progress.record!(user: user, kind: :ship_project, subject: create_project(user: user))
    devlog_step = campaign.steps.second

    # Creating a devlog fires the hook itself — no explicit record! needed.
    project = create_project(user: user)
    2.times { create_devlog(project) }
    assert_not enrollment.reload.done?(devlog_step)
    assert_equal 2, enrollment.progress_on(devlog_step)

    create_devlog(project)
    assert enrollment.reload.done?(devlog_step)
  end

  test "finishing the last step pays gems, grants the badge, offers the merch" do
    campaign = create_published_campaign
    user = create_user
    enrollment = CampaignEnrollment.start!(user: user, campaign: campaign)

    Campaigns::Progress.record!(user: user, kind: :ship_project, subject: create_project(user: user))
    texts = dm_texts_from do
      Campaigns::Progress.record!(user: user, kind: :ship_project, subject: create_project(user: user))
    end

    assert enrollment.reload.completed?
    assert enrollment.reward_pending?
    entry = LedgerEntry.campaign_completed.sole
    assert_equal 2, entry.gems
    assert_equal 0, entry.coins
    assert user.badges.exists?(key: campaign.badge_key)
    assert_includes texts.sole, "beaten The Kiverian Road"
    assert_includes texts.sole, "Road patch"
    assert_includes texts.sole, "Roadwalker"
  end

  test "reward! called twice pays once" do
    campaign = create_published_campaign
    user = create_user
    enrollment = CampaignEnrollment.create!(campaign: campaign, user: user, status: :completed,
                                            started_at: 1.day.ago, completed_at: Time.current)

    Campaigns::Progress.reward!(enrollment)
    Campaigns::Progress.reward!(enrollment)

    assert_equal 1, LedgerEntry.campaign_completed.count
    assert_equal 1, user.badges.where(key: campaign.badge_key).count
  end

  test "two ship steps need two distinct projects" do
    campaign = create_published_campaign
    user = create_user
    enrollment = CampaignEnrollment.start!(user: user, campaign: campaign)
    project = create_project(user: user)

    Campaigns::Progress.record!(user: user, kind: :ship_project, subject: project)
    Campaigns::Progress.record!(user: user, kind: :ship_project, subject: project)

    assert enrollment.reload.active?
    assert_equal campaign.steps.second, enrollment.current_step
  end

  test "accrual freezes when the campaign is unpublished" do
    campaign = create_published_campaign
    user = create_user
    CampaignEnrollment.start!(user: user, campaign: campaign)
    campaign.unpublish!

    Campaigns::Progress.record!(user: user, kind: :ship_project, subject: create_project(user: user))
    assert_equal 0, CampaignStepAction.count
  end

  test "a broken campaign never breaks the act that triggered it" do
    campaign = create_published_campaign
    user = create_user
    CampaignEnrollment.start!(user: user, campaign: campaign)

    # A nil subject fails the action's validations inside the engine; the
    # rescue must swallow it rather than blow up the ship that triggered it.
    assert_nothing_raised do
      Campaigns::Progress.record!(user: user, kind: :ship_project, subject: nil)
    end
    assert_equal 0, CampaignStepAction.count
  end
end
