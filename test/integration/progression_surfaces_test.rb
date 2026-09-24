# frozen_string_literal: true

require "test_helper"

class ProgressionSurfacesTest < ActionDispatch::IntegrationTest
  test "a reviewer sees how far along the participant is" do
    project = create_shipped_project
    project.user.badges.find_by!(key: "first_ship").pin!
    sign_in_as(create_reviewer)

    get review_project_path(project)

    assert_response :success
    assert_select "body", text: /Squire/
    assert_select "body", text: /1 ship/
    assert_select "body", text: /First Light/, count: 0
  end

  test "a first-timer is called out in words, not left to be inferred" do
    sign_in_as(create_reviewer)

    get review_project_path(create_shipped_project)

    assert_select "body", text: /First time through/
  end

  test "somebody several ships in is not" do
    user = create_user
    5.times { create_shipped_project(user: user) }
    sign_in_as(create_reviewer)

    get review_project_path(user.projects.first)

    assert_select "body", text: /First time through/, count: 0
    assert_select "body", text: /5 ships/
  end

  test "no progression surface implies a shop or a price" do
    user = create_shipped_project.user
    user.update!(username: "bramric")
    sign_in_as(user)

    [ profile_path(user.username) ].each do |path|
      get path

      assert_response :success
      column = css_select("main").map(&:text).join
      assert_no_match(/\b(buy|purchase|price|cost|shop|redeem)\b/i, column,
                      "#{path} puts a price on something")
    end
  end

  test "no progression surface promises a prize" do
    user = create_user(username: "bramric")
    sign_in_as(user)

    [ profile_path(user.username), inventory_path ].each do |path|
      get path

      assert_no_match(/\bprize|reward\b/i, response.body, "#{path} promises something undecided")
    end
  end
end
