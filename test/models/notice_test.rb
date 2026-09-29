# frozen_string_literal: true

require "test_helper"

class NoticeTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  test "every optional category can be muted by its own key" do
    user = create_user

    Notice::OPTIONAL_KEYS.each do |key|
      user.keep_notices!(Notice::KEYS - [ key ])

      assert_not Notice.wanted?(user, key), "#{key} is still wanted after being muted"
      (Notice::KEYS - [ key ]).each { |other| assert Notice.wanted?(user, other) }
    end
  end

  test "required categories cannot be muted, even by a stale column value" do
    user = create_user
    user.update_column(:muted_notices, Notice::KEYS)

    (Notice::KEYS - Notice::OPTIONAL_KEYS).each { |key| assert Notice.wanted?(user.reload, key) }
  end

  test "the global switch beats every individual one" do
    user = create_user(slack_dms: false)

    Notice::KEYS.each { |key| assert_not Notice.wanted?(user, key) }
  end

  test "a category nobody has heard of is never wanted" do
    assert_not Notice.wanted?(create_user, :nonsense)
  end

  test "an account that has never touched the switches wants everything" do
    user = create_user

    assert_empty user.muted_notices
    Notice::KEYS.each { |key| assert Notice.wanted?(user, key) }
  end

  test "keys that are not in the catalogue are dropped on the way out of the column" do
    user = create_user
    user.update_column(:muted_notices, [ "streak", "removed_category" ])

    assert_equal [ "streak" ], user.reload.muted_notices
  end

  test "a muted category never reaches the queue" do
    user = create_user
    user.keep_notices!(Notice::KEYS - [ "streak" ])

    assert_no_enqueued_jobs only: SlackDmJob do
      assert_not Notice.deliver(user: user, category: :streak, template: :streak_at_risk, path: "/home")
    end
  end

  test "a notice with nowhere to go is a bug and says so" do
    assert_raises(ArgumentError) do
      Notice.deliver(user: create_user, category: :welcome, template: :welcome, path: nil)
    end
  end
end
