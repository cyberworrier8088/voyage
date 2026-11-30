# frozen_string_literal: true

require "test_helper"

# Ways progress could be gamed or misreported: one devlog posted, deleted and posted again counting twice,
# a deleted devlog still counting, a finished step losing credit when its devlog goes, and a suspended
# member being told they are over 18.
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

  test "a deleted devlog stops counting toward an unfinished devlog step" do
    first = create_devlog(@project)
    assert_equal 1, @enrollment.progress_on(@campaign.steps.first)

    delete project_devlog_path(@project, first)
    assert_equal 0, @enrollment.progress_on(@campaign.steps.first)

    create_devlog(@project)
    assert_equal 1, @enrollment.progress_on(@campaign.steps.first)
    assert_not @enrollment.done?(@campaign.steps.first)
    File.write(Rails.root.join("tmp/screenshots/campaign_devlog_delete.json"),
               JSON.pretty_generate(@enrollment.step_actions.reload.as_json))
  end

  test "a finished devlog step keeps its credit when a devlog is deleted afterwards" do
    first = create_devlog(@project)
    create_devlog(@project)
    assert @enrollment.done?(@campaign.steps.first)

    delete project_devlog_path(@project, first)
    assert @enrollment.done?(@campaign.steps.first)
  end

  test "a member who ages out mid-campaign stops progressing and collecting prizes" do
    @user.update!(aged_out: true)
    create_devlog(@project)
    create_devlog(@project)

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
