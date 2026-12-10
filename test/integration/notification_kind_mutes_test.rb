# frozen_string_literal: true

require "test_helper"

class NotificationKindMutesTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_user(username: "hornet", muted_notices: %w[streak])
    @devlog = create_devlog(create_shipped_project(user: @owner))
    @fan = create_user(username: "sly")
  end

  test "a muted kind creates no notification until it's switched back on" do
    sign_in_as @owner
    patch settings_path, params: { notification_kinds: [ "", *(Notification::MUTABLE_KINDS.keys - %w[like]), "review" ] }
    assert_equal %w[like], @owner.reload.muted_notification_kinds
    assert_equal %w[streak], @owner.muted_notices

    sign_in_as @fan
    post devlog_like_path(@devlog)
    delete devlog_like_path(@devlog)
    assert_equal 0, @owner.notifications.like.count

    sign_in_as @owner
    patch settings_path, params: { notification_kinds: [ "", *Notification::MUTABLE_KINDS.keys ] }
    assert_empty @owner.reload.muted_notification_kinds

    sign_in_as @fan
    post devlog_like_path(@devlog)
    note = @owner.notifications.like.sole
    assert_equal @devlog, note.subject
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/notification-kind-unmuted.json"), JSON.pretty_generate(note.as_json))
  end
end
