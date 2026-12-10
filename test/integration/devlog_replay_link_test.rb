# frozen_string_literal: true

require "test_helper"

class DevlogReplayLinkTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_veteran(name: "Cornifer", tour_seen_at: nil)
    sign_in_as(@user)
  end

  test "the devlog replay is hidden while the only project is the practice project" do
    create_tutorial_project(@user, finished: true)

    get overview_path

    assert_response :success
    assert_select "a", text: "Replay the devlog tutorial", count: 0
  end

  test "the devlog replay links to the latest real project once there is one" do
    create_tutorial_project(@user, finished: true)
    project = create_project(user: @user)

    get overview_path

    assert_select "a[href=?]", project_path(project, tour: "devlog"), text: "Replay the devlog tutorial"
  end
end
