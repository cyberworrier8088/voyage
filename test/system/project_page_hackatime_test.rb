# frozen_string_literal: true

require "application_system_test_case"

class ProjectPageHackatimeSystemTest < ApplicationSystemTestCase
  teardown do
    page.driver.browser.manage.window.resize_to(1400, 1100)
  end

  test "a member without Hackatime is told to connect it, and the actions sit beside the title on wide screens" do
    user = create_user(username: "bramric")
    project = create_project(user: user, title: "Lighthouse lamp", hackatime_names: [])
    sign_in_as user

    page.driver.browser.manage.window.resize_to(1280, 800)
    visit project_path(project)
    assert_text "Connect Hackatime to post devlogs and ship this project."
    assert_button "Connect Hackatime"
    title = find(".project-head__title").rect
    actions = find(".project-top > .project-head__actions").rect
    assert_operator actions.x, :>, title.x + title.width, "the actions sit to the right of the title"
    assert_operator actions.y, :<, title.y + title.height, "the actions share the title's row"
    screenshot "project_page_actions_wide"

    page.driver.browser.manage.window.resize_to(390, 844)
    visit project_path(project)
    actions = find(".project-top > .project-head__actions").rect
    assert_operator actions.y, :>, find(".project-head__title").rect.y, "the actions sit under the title on a phone"
    screenshot "project_page_actions_phone"
  end

  test "a member with Hackatime connected sees no notice" do
    user = connected_user(username: "wren")
    project = create_project(user: user, title: "Lighthouse lamp")
    sign_in_as user
    visit project_path(project)
    assert_selector ".project-head__title", text: "Lighthouse lamp"
    assert_no_text "Connect Hackatime to post devlogs"
  end
end
