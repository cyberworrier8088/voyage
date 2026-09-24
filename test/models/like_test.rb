# frozen_string_literal: true

require "test_helper"

class LikeTest < ActiveSupport::TestCase
  setup do
    @owner = create_user(username: "bramric")
    @project = create_shipped_project(user: @owner)
    @devlog = create_devlog(@project)
  end

  test "liking your own devlog is refused" do
    assert_raises(ActiveRecord::RecordInvalid) { @owner.like!(@devlog) }
  end
end
