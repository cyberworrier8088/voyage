# frozen_string_literal: true

require "test_helper"

class ProjectHeaderInSheetTest < ActionDispatch::IntegrationTest
  test "another member's project page puts the cover, title, author and follow in the sheet" do
    owner = create_user(username: "welsey")
    project = create_project(user: owner, title: "Pocket Voyagers", description: "Little voyagers on any page.")
    sign_in_as(create_user)

    get project_path(project)

    assert_response :success
    assert_select ".project-sheet" do
      assert_select ".project-sheet__shot + .project-sheet__head"
      assert_select ".project-sheet__head h1.project-head__title", text: "Pocket Voyagers"
      assert_select ".project-sheet__head .project-head__blurb", text: "Little voyagers on any page."
      assert_select ".project-sheet__head .project-head__meta a", text: owner.display_name
      assert_select ".project-sheet__head .project-head__actions"
    end
    assert_select ".project-page > .project-head", count: 0

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/project_header_in_sheet.html"), response.body)
  end

  test "the owner's project page puts the title, actions and ship blockers in the sheet" do
    owner = create_user(username: "welsey")
    project = create_project(user: owner, title: "Pocket Voyagers", description: "Little voyagers on any page.")
    sign_in_as(owner)

    get project_path(project)

    assert_response :success
    assert_select ".project-view .project-sheet" do
      assert_select ".project-sheet__head h1.project-head__title", text: "Pocket Voyagers"
      assert_select ".project-sheet__head .project-head__actions a", text: "Public view"
      assert_select ".project-sheet__head #ship-blockers"
    end
    assert_select ".project-page > .project-head", count: 0

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/project_header_in_sheet_owner.html"), response.body)
  end
end
