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

  test "a change nobody would audit leaves no entry" do
    assert_no_difference "AdminAction.count" do
      @user.update!(tagline: "Builds things")
    end
  end

  test "a sign-in rewriting name and email leaves no entry" do
    Current.set(actor: nil) do
      assert_no_difference "AdminAction.count" do
        @user.update!(name: "Renamed", email: "renamed@example.com")
      end
    end
  end

  test "an admin editing their own account is an audit entry" do
    Current.actor = @admin

    assert_difference "AdminAction.count", 1 do
      @admin.update!(hackatime_start_on: Date.new(2026, 7, 1))
    end
    assert_equal @admin, AdminAction.last.actor
    assert_equal @admin, AdminAction.last.target
  end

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
