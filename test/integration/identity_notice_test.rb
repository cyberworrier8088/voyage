# frozen_string_literal: true

require "test_helper"

class IdentityNoticeTest < ActionDispatch::IntegrationTest
  setup do
    @member = create_user(onboarding_step: :done, ysws_eligible: false, verification_status: "pending")
    sign_in_as @member
  end

  test "an unverified member gets one identity prompt in the bell and no banner" do
    get projects_path

    assert_select ".verify-banner", count: 0
    assert_equal [ "We need to verify your identity before we can ship prizes" ], @member.notifications.identity.pluck(:title)

    get overview_path
    assert_select ".alerts__item", text: /verify your identity/
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/bell_identity_prompt.html"), response.body)
  end

  test "a repeat sync does not add a second prompt" do
    @member.sync_identity_notice!
    @member.sync_identity_notice!

    assert_equal 1, @member.notifications.identity.count
  end

  test "the prompt is removed once Hack Club Auth verifies the member" do
    @member.sync_identity_notice!
    @member.apply_verification!(status: "verified", eligible: true)

    assert_empty @member.notifications.identity
  end

  test "turning on ship override rewrites the prompt for a member cleared to ship" do
    @member.sync_identity_notice!
    sign_in_as create_user(role: :super_admin)

    patch admin_user_path(@member), params: { user: { ship_override: "1" } }

    notice = @member.notifications.identity.sole
    assert_equal "We're still verifying your identity", notice.title
    assert_equal "An organizer has cleared you to ship in the meantime.", notice.body
  end

  test "the backfill gives existing unverified members a prompt and skips verified ones" do
    waiting = create_user(onboarding_step: :done, ysws_eligible: false, verification_status: "pending")
    verified = create_user(onboarding_step: :done, ysws_eligible: true, verification_status: "verified")
    Notification.identity.delete_all

    require Rails.root.join("db/migrate/20261211160000_backfill_identity_notices")
    ActiveRecord::Migration.suppress_messages { BackfillIdentityNotices.new.up }

    assert_equal 1, waiting.notifications.identity.count
    assert_empty verified.notifications.identity
  end
end
