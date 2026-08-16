# frozen_string_literal: true

require "test_helper"

class AdminActionTest < ActiveSupport::TestCase
  setup do
    @admin = create_user(role: :super_admin)
    @user = create_user
    Current.actor = @admin
  end

  teardown { Current.actor = nil }

  test "an entry cannot be edited once it is written" do
    @user.update!(role: :reviewer)
    entry = AdminAction.last

    assert_raises(ActiveRecord::ReadOnlyRecord) { entry.update!(action: "nothing.happened") }
  end

  test "handing out a role is trailed with who did it and what it was before" do
    @user.update!(role: :reviewer)
    entry = AdminAction.last

    assert_equal @admin, entry.actor
    assert_equal @user, entry.target
    assert_equal "user.updated", entry.action
    assert_equal({ "from" => "participant", "to" => "reviewer" }, entry.details["role"])
  end

  test "moving somebody's counting start date is trailed" do
    @user.update!(hackatime_start_on: Date.new(2026, 7, 1))

    assert_equal({ "from" => nil, "to" => "2026-07-01" }, AdminAction.last.details["hackatime_start_on"])
  end

  # Name and email are copied from the provider on every sign-in. Trailing them
  # would fill the log with entries no admin caused.
  test "a change nobody would audit leaves no entry" do
    assert_no_difference "AdminAction.count" do
      @user.update!(name: "Renamed")
    end
  end

  test "an admin editing their own account is not an audit entry" do
    Current.actor = @admin

    assert_no_difference "AdminAction.count" do
      @admin.update!(hackatime_start_on: Date.new(2026, 7, 1))
    end
  end

  # A console session or a job has no actor, and an entry blaming nobody is
  # worse than no entry: it reads as though somebody did it.
  test "a change with no actor is not attributed to anyone" do
    Current.actor = nil

    assert_no_difference "AdminAction.count" do
      @user.update!(role: :reviewer)
    end
  end

  test "a user with an audit trail cannot be destroyed" do
    @user.update!(role: :reviewer)
    Current.actor = nil

    assert_not @user.destroy, "the trail must outlive any attempt to clear it"
    assert_not @admin.destroy, "and so must the record of who wrote it"
  end
end

class AdminSettingsAuditTest < ActionDispatch::IntegrationTest
  test "closing and reopening the round is trailed" do
    admin = create_user(admin: true)
    sign_in_as(admin)

    post lock_admin_settings_path, params: { locked_message: "Round over." }

    assert_equal "settings.locked", AdminAction.last.action
    assert_equal admin, AdminAction.last.actor

    post unlock_admin_settings_path

    assert_equal "settings.unlocked", AdminAction.last.action
  end

  test "changing the program-wide start date is trailed with the old value" do
    sign_in_as(create_user(admin: true))
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 1, 1))

    patch admin_settings_path, params: { setting: { default_hackatime_start_on: "2026-06-01" } }

    entry = AdminAction.where(action: "settings.updated").last

    assert_equal({ "from" => "2026-01-01", "to" => "2026-06-01" },
                 entry.details["default_hackatime_start_on"])
  end

  test "a settings save that changes nothing leaves no entry" do
    sign_in_as(create_user(admin: true))

    assert_no_difference "AdminAction.where(action: 'settings.updated').count" do
      patch admin_settings_path, params: { setting: { patch_notes: Setting.current.patch_notes.to_s } }
    end
  end
end
