# frozen_string_literal: true

require "test_helper"

class NoticeTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  test "every category in the catalogue can be muted by its own key" do
    user = create_user

    Notice::KEYS.each do |key|
      user.keep_notices!(Notice::KEYS - [ key ])

      assert_not Notice.wanted?(user, key), "#{key} is still wanted after being muted"
      assert Notice.wanted?(user, Notice::KEYS.first == key ? Notice::KEYS.second : Notice::KEYS.first)
    end
  end

  test "the global switch beats every individual one" do
    user = create_user(slack_dms: false)

    Notice::KEYS.each { |key| assert_not Notice.wanted?(user, key) }
  end

  test "a category nobody has heard of is never wanted" do
    assert_not Notice.wanted?(create_user, :nonsense)
  end

  # The column stores what is *off*, so a category added after somebody last
  # opened the panel is on for them rather than silently missing.
  test "an account that has never touched the switches wants everything" do
    user = create_user

    assert_empty user.muted_notices
    Notice::KEYS.each { |key| assert Notice.wanted?(user, key) }
  end

  test "keys that are not in the catalogue are dropped on the way out of the column" do
    user = create_user
    user.update_column(:muted_notices, [ "verdict", "removed_category" ])

    assert_equal [ "verdict" ], user.reload.muted_notices
  end

  test "delivering enqueues one job" do
    user = create_user

    assert_enqueued_with(job: SlackDmJob) do
      assert Notice.deliver(user: user, category: :welcome, text: "hi", path: "/home")
    end
  end

  test "a muted category never reaches the queue" do
    user = create_user
    user.keep_notices!(Notice::KEYS - [ "welcome" ])

    assert_no_enqueued_jobs only: SlackDmJob do
      assert_not Notice.deliver(user: user, category: :welcome, text: "hi", path: "/home")
    end
  end

  test "a notice with nowhere to go is a bug and says so" do
    assert_raises(ArgumentError) do
      Notice.deliver(user: create_user, category: :welcome, text: "hi", path: nil)
    end
  end
end
