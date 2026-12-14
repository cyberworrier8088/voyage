# frozen_string_literal: true

require "test_helper"

class CampaignStepNewProjectTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    @campaign = create_published_campaign
    sign_in_as(@user)
    post campaign_enrollments_path, params: { campaign_id: @campaign.id }
  end

  test "a member with no project goes from the ship step to the first-project question" do
    get map_region_path(@campaign.region_id)

    assert_select ".campaign-scene__actions a[href=?]", new_project_path, text: /New project/
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/campaign_step_new_project.html"), response.body)

    get new_project_path

    assert_select "#idea-step h2", text: /Do you know what project you want to make\?/
  end

  test "a member with a project keeps the link to their projects" do
    create_project(user: @user)

    get map_region_path(@campaign.region_id)

    assert_select ".campaign-scene__actions a[href=?]", projects_path, text: /Open projects/
    assert_select ".campaign-scene__actions a[href=?]", new_project_path, count: 0
  end

  test "the ship step links to projects while submissions are locked" do
    Setting.lock!

    get map_region_path(@campaign.region_id)

    assert_select ".campaign-scene__actions a[href=?]", projects_path, text: /Open projects/
  end
end
