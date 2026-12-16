# frozen_string_literal: true

require "test_helper"

class CampaignPanelDeletedProjectTest < ActionDispatch::IntegrationTest
  test "home renders after the project behind a finished devlog step is deleted" do
    campaign = create_published_campaign
    campaign.steps.first.update!(kind: :write_devlogs, requirement: 1, descriptor: "Write a devlog")
    user = create_user
    project = create_project(user: user)
    enrollment = CampaignEnrollment.start!(user: user, campaign: campaign)
    create_devlog(project, media: [ screenshot_upload ])
    assert enrollment.reload.done?(campaign.steps.first)
    assert project.delete_by!(actor: user)

    sign_in_as user
    get overview_path

    assert_response :success
    assert_no_match(/a devlog on/, response.body)
    File.write(Rails.root.join("tmp/screenshots/campaign_panel_deleted_project.html"), response.body)
  end
end
