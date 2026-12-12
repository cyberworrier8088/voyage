# frozen_string_literal: true

require "application_system_test_case"

class ProjectHeaderInSheetSystemTest < ApplicationSystemTestCase
  test "the sheet with the title stays in view while devlogs scroll" do
    owner = create_user(username: "welsey")
    project = create_project(user: owner, title: "Pocket Voyagers",
                             description: "Summon little voyagers to hang out with you on any website you like.")
    6.times { |i| create_devlog(project, body: "Devlog #{i}. " + ("Animations got a lot better this week. " * 12)) }
    sign_in_as(create_user)
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))

    visit project_path(project)
    page.save_screenshot(Rails.root.join("tmp/screenshots/project_header_in_sheet_top.png").to_s)

    page.execute_script("window.scrollTo(0, 1500)")
    top = page.evaluate_script("document.querySelector('.project-sheet__head .project-head__title').getBoundingClientRect().top")
    assert_operator top, :>=, 0
    assert_operator top, :<, 600
    page.save_screenshot(Rails.root.join("tmp/screenshots/project_header_in_sheet_scrolled.png").to_s)
  end
end
