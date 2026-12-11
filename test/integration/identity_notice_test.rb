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
end
