# frozen_string_literal: true

require "test_helper"

class LikeTest < ActiveSupport::TestCase
  setup do
    @owner = create_user(username: "bramric")
    @project = create_shipped_project(user: @owner)
    @devlog = create_devlog(@project)
  end

  test "someone can like a devlog once" do
    fan = create_user
    assert fan.like!(@devlog)
    assert_not fan.like!(@devlog)
    assert_equal 1, @devlog.likes.count
  end

  test "liking your own devlog is refused" do
    assert_raises(ActiveRecord::RecordInvalid) { @owner.like!(@devlog) }
  end

  test "a devlog on a hidden profile cannot be liked" do
    @owner.update!(profile_public: false)
    assert_raises(ActiveRecord::RecordInvalid) { create_user.like!(@devlog.reload) }
  end

  test "unliking takes the row away" do
    fan = create_user
    fan.like!(@devlog)
    assert fan.unlike!(@devlog)
    assert_not fan.likes?(@devlog)
  end
end
