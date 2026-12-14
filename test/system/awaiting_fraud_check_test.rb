# frozen_string_literal: true

require "application_system_test_case"

class AwaitingFraudCheckTest < ApplicationSystemTestCase
  test "a finished campaign and coins waiting on the fraud check say so" do
    user = create_user(username: "bramric")
    user.update!(tour_seen_at: 2.days.ago)
    campaign = create_published_campaign
    CampaignEnrollment.start!(user: user, campaign: campaign)
    reviewer = create_reviewer
    2.times do
      project = create_shipped_project(user: user)
      project.update_columns(integrity_status: Project.integrity_statuses[:pending])
      record_ship_hours(project.reload, seconds: 6 * 3600)
      project.approve!(reviewer: reviewer, message: "Nice.", justification: "Checked.",
                       hours: project.next_hour_review(reviewer: reviewer))
    end

    sign_in_as user
    visit "/map/1"
    assert_selector ".campaign-scene__status", text: "Awaiting fraud check"
    screenshot "awaiting-fraud-check/campaign"

    find(".band__chip--coins").click
    assert_selector ".balance-popover dt", text: "Awaiting fraud check"
    screenshot "awaiting-fraud-check/popover"

    visit coins_path
    assert_text "awaiting fraud check"
    screenshot "awaiting-fraud-check/coins"

    visit project_path(user.projects.last)
    assert_text "awaiting fraud check"
    screenshot "awaiting-fraud-check/project"
  end
end
