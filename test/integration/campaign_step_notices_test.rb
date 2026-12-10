# frozen_string_literal: true

require "test_helper"

class CampaignStepNoticesTest < ActionDispatch::IntegrationTest
  test "muting campaign steps stops the Slack DM but keeps the bell notification" do
    campaign = create_published_campaign
    campaign.steps.first.update!(kind: :follow_user, descriptor: "Follow someone")
    member = create_user(username: "hornet")
    other = create_user(username: "sly")
    CampaignEnrollment.start!(user: member, campaign: campaign.reload)
    sign_in_as member

    patch settings_path, params: { notices: [ "", *(Notice::OPTIONAL_KEYS - %w[campaign_step]) ] }
    assert_equal %w[campaign_step], member.reload.muted_notices

    assert_no_enqueued_jobs(only: SlackDmJob) do
      post follows_path, params: { followable_type: "User", followable_id: other.id }
    end

    bell = member.notifications.campaign.sole
    assert_equal "You finished a step on #{campaign.title}!", bell.title
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/campaign-step-muted.json"), JSON.pretty_generate(bell.as_json))
  end
end
