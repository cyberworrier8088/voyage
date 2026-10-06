# frozen_string_literal: true

require "test_helper"

class ProgressionSurfacesTest < ActionDispatch::IntegrationTest
  test "a reviewer sees how far along the participant is" do
    project = create_shipped_project
    LedgerEntry.grant!(user: project.user, kind: :granted, actor: create_user(admin: true),
                       coins: Keep::RANKS.second.first, reason: "Helped.")
    project.user.badges.find_by!(key: "first_ship").pin!
    sign_in_as(create_reviewer)

    get review_project_path(project)

    assert_response :success
    assert_select ".review-card", text: /Squire/
    assert_select ".review-card", text: /First ship/
    assert_select "body", text: /First Light/, count: 0
  end

  test "somebody several ships in is not" do
    user = create_user
    5.times { create_shipped_project(user: user) }
    sign_in_as(create_reviewer)

    get review_project_path(user.projects.first)

    assert_select ".review-card", text: /First ship/, count: 0
    assert_select ".review-card", text: /5 ships/
  end
end
