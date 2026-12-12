# frozen_string_literal: true

require "test_helper"

class CampaignMediaDevlogBackfillTest < ActiveSupport::TestCase
  setup do
    @campaign = create_published_campaign
    @campaign.steps.first.update!(kind: :write_devlogs, requirement: 2, descriptor: "Write 2 devlogs")
    @campaign.steps.find_by!(position: 2).update!(kind: :write_devlogs, descriptor: "Write one more")
    @campaign.reload
    @user = create_user
    @project = create_project(user: @user)
  end

  # Posted before the member enrolls, so the live callback has no enrollment to count them toward.
  def media_devlog(at:)
    travel_to(at) { create_devlog(@project, media: [ screenshot_upload ]) }
  end

  def enroll(started_at:)
    CampaignEnrollment.start!(user: @user, campaign: @campaign).tap { it.update_columns(started_at: started_at) }
  end

  test "counts media devlogs posted after the step opened, once, without spilling into the next step" do
    media_devlog(at: 3.days.ago)
    travel_to(1.day.ago) { create_devlog(@project) }
    counted = Array.new(3) { |n| media_devlog(at: (20 - n).hours.ago) }
    enrollment = enroll(started_at: 2.days.ago)

    assert_equal 2, Campaigns::MediaDevlogBackfill.call
    assert_equal 0, Campaigns::MediaDevlogBackfill.call

    enrollment.reload
    assert enrollment.done?(@campaign.steps.first)
    assert_equal counted.first(2), enrollment.step_actions.order(:id).map(&:subject)
    assert_equal "Write one more", enrollment.current_step.descriptor
    File.write(Rails.root.join("tmp/screenshots/campaign_media_devlog_backfill.json"),
               JSON.pretty_generate(enrollment.step_actions.as_json))
  end

  test "leaves parked enrollments alone" do
    media_devlog(at: 1.day.ago)
    enrollment = enroll(started_at: 2.days.ago)
    enrollment.update!(status: :parked)

    assert_equal 0, Campaigns::MediaDevlogBackfill.call
    assert_empty enrollment.step_actions
  end
end
