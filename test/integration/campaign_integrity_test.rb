# frozen_string_literal: true

require "test_helper"

# Ways progress could be gamed or misreported: devlogs without media counting, a finished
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

  test "devlogs with media count toward a devlog step when posted, before the project ships" do
    create_devlog(@project, media: [ screenshot_upload ])
    assert_equal 1, @enrollment.progress_on(@campaign.steps.first)

    create_devlog(create_project(user: @user), media: [ screenshot_upload(filename: "clip.mp4", type: "video/mp4") ])

    assert @enrollment.reload.done?(@campaign.steps.first)
    assert_not @project.reload.submitted?
    File.write(Rails.root.join("tmp/screenshots/campaign_devlog_with_media.json"),
               JSON.pretty_generate(@enrollment.step_actions.reload.as_json))
  end

  test "devlogs without media never count, even once the project is reviewed and paid" do
    create_devlog(@project)
    create_devlog(@project)
    release_project(@project)

    assert_equal 0, @enrollment.reload.progress_on(@campaign.steps.first)
  end

  test "a devlog counts once media is added to it in an edit, and only once" do
    devlog = create_devlog(@project)
    assert_equal 0, @enrollment.progress_on(@campaign.steps.first)

    devlog.edit!(media: [ screenshot_upload ])
    devlog.edit!(body: "#{devlog.body} Also tidied the streak page.")

    assert_equal 1, @enrollment.reload.progress_on(@campaign.steps.first)
  end

  test "devlogs posted before the step opened don't count when they're reviewed or edited later" do
    devlog = create_devlog(@project, media: [ screenshot_upload ])
    other = create_devlog(@project, media: [ screenshot_upload ])
    CampaignStepAction.where(subject: [ devlog, other ]).delete_all
    @enrollment.step_completions.delete_all
    devlog.update_columns(created_at: 1.day.ago)
    other.update_columns(created_at: 1.day.ago)
    @enrollment.update_columns(started_at: 1.hour.ago)
    @project.ship!(actor: @user)

    assert devlog.approve!(reviewer: create_reviewer)
    other.edit!(body: "#{other.body} Fixed a typo.")

    assert_equal 0, @enrollment.reload.progress_on(@campaign.steps.first)
  end

  test "a rejected devlog loses its credit on an unfinished step and doesn't count again" do
    devlog = create_devlog(@project, media: [ screenshot_upload ])
    assert_equal 1, @enrollment.progress_on(@campaign.steps.first)

    @project.ship!(actor: @user)
    assert devlog.reject!(reviewer: create_reviewer, note: "Screenshot is unrelated.")
    devlog.edit!(body: "#{devlog.body} Added context.")

    assert_equal 0, @enrollment.reload.progress_on(@campaign.steps.first)
  end

  test "a deleted devlog loses its credit on an unfinished step" do
    devlog = create_devlog(@project, media: [ screenshot_upload ])
    assert_equal 1, @enrollment.progress_on(@campaign.steps.first)

    devlog.destroy!

    assert_equal 0, @enrollment.reload.progress_on(@campaign.steps.first)
  end

  test "a member who ages out mid-campaign stops progressing and collecting prizes" do
    @user.update!(aged_out: true)
    create_devlog(@project, media: [ screenshot_upload ])
    create_devlog(@project, media: [ screenshot_upload ])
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
