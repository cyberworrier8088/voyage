# frozen_string_literal: true

require "test_helper"

# Each act that can feed a campaign actually does, from the model that
# records it — not just when the engine is called by hand.
class CampaignHooksTest < ActiveSupport::TestCase
  def campaign_with_step(kind, region_id: 1)
    campaign = create_published_campaign(region_id: region_id)
    campaign.steps.first.update!(kind: kind, descriptor: "Do the thing")
    campaign.reload
  end

  test "shipping a project feeds a ship step" do
    campaign = campaign_with_step(:ship_project)
    user = create_user
    enrollment = CampaignEnrollment.start!(user: user, campaign: campaign)

    project = create_shipped_project(user: user)

    assert enrollment.reload.done?(campaign.steps.first)
    assert_equal project, enrollment.step_actions.sole.subject
  end

  test "a profile comment feeds the step, but not on your own page" do
    campaign = campaign_with_step(:comment_on_profile)
    author = create_user(username: "bramric")
    enrollment = CampaignEnrollment.start!(user: author, campaign: campaign)

    ProfileComment.create!(user: author, author: author, body: "Note to self.")
    assert_equal 0, enrollment.step_actions.count

    page = create_user(username: "cornifer")
    ProfileComment.create!(user: page, author: author, body: "Good work.")
    assert_equal page, enrollment.step_actions.sole.subject
  end

  test "a project comment feeds the step" do
    campaign = campaign_with_step(:comment_on_project)
    author = create_user(username: "bramric")
    enrollment = CampaignEnrollment.start!(user: author, campaign: campaign)

    owner = create_user(username: "cornifer")
    project = create_project(user: owner)
    project.update!(status: :approved)

    ProjectComment.create!(project: project, author: author, body: "Neat build.")
    assert_equal project, enrollment.step_actions.sole.subject
  end

  test "follows feed user and project steps by type" do
    campaign = campaign_with_step(:follow_user)
    follower = create_user(username: "bramric")
    enrollment = CampaignEnrollment.start!(user: follower, campaign: campaign)

    someone = create_user(username: "cornifer")
    follower.follows.create!(followable: someone)
    assert_equal someone, enrollment.step_actions.sole.subject

    # A project follow doesn't feed a follow_user step.
    project = create_project(user: someone)
    project.update!(status: :approved)
    follower.follows.create!(followable: project)
    assert_equal 1, enrollment.step_actions.count
  end
end
