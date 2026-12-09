# frozen_string_literal: true

require "test_helper"

# Ways progress could be gamed or misreported: unreviewed devlogs on throwaway drafts counting, a finished
# step losing credit, and a suspended member being told they are over 18.
class CampaignIntegrityTest < ActionDispatch::IntegrationTest
  setup do
    @campaign = create_published_campaign
    @campaign.steps.first.update!(kind: :write_devlogs, requirement: 2, descriptor: "Write 2 devlogs")
    @campaign.reload
    @user = create_user
    @project = create_project(user: @user)
    @enrollment = CampaignEnrollment.start!(user: @user, campaign: @campaign)
    sign_in_as @user
  end

  test "devlogs count toward a devlog step only once they're reviewed and paid" do
    2.times { create_devlog(create_project(user: @user)) }
    create_devlog(@project)
    create_devlog(@project)
    assert_equal 0, @enrollment.progress_on(@campaign.steps.first)

    release_project(@project)

    assert @enrollment.reload.done?(@campaign.steps.first)
    File.write(Rails.root.join("tmp/screenshots/campaign_devlog_reviewed.json"),
               JSON.pretty_generate(@enrollment.step_actions.reload.as_json))
  end

  test "a member who ages out mid-campaign stops progressing and collecting prizes" do
    create_devlog(@project)
    create_devlog(@project)
    @user.update!(aged_out: true)
    release_project(@project)

    assert_equal 0, @enrollment.progress_on(@campaign.steps.first)
    assert_empty Campaigns::Progress.collect_prizes!(@enrollment)
    assert_empty @enrollment.step_completions
  end

  test "a suspended member is told they are suspended, not that they are over 18" do
    member = create_user(suspended_at: Time.current)
    enrollment = CampaignEnrollment.start!(user: member, campaign: create_published_campaign(region_id: 2, title: "Blair"))

    assert_equal [ "Your account is suspended, so you can't start a campaign." ], enrollment.errors.full_messages
  end
end
