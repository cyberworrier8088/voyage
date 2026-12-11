# frozen_string_literal: true

require "application_system_test_case"

class ProjectPageHackatimeSystemTest < ApplicationSystemTestCase
  teardown do
    page.driver.browser.manage.window.resize_to(1400, 1100)
  end

  test "a member without Hackatime is told to connect it in the sheet beside the devlog panel" do
    user = create_user(username: "bramric")
    project = create_project(user: user, title: "Hotspot lamp", hackatime_names: [])
    sign_in_as user

    page.driver.browser.manage.window.resize_to(1280, 800)
    visit project_path(project)
    within(".project-sheet__head") do
      assert_text "Connect Hackatime to post devlogs and ship this project."
      assert_button "Connect Hackatime"
    end
    sheet = find(".project-sheet").rect
    main = find(".project-page__main").rect
    assert_operator main.x, :>=, sheet.x + sheet.width, "the main column sits to the right of the sheet"
    screenshot "project_page_actions_wide"

    page.driver.browser.manage.window.resize_to(390, 844)
    visit project_path(project)
    actions = find(".project-head__actions").rect
    assert_operator actions.y, :>, find(".project-head__title").rect.y, "the actions sit under the title on a phone"
    screenshot "project_page_actions_phone"
  end

  test "a member with Hackatime connected sees no notice" do
    user = connected_user(username: "wren")
    project = create_project(user: user, title: "Hotspot lamp")
    sign_in_as user
    visit project_path(project)
    assert_selector ".project-head__title", text: "Hotspot lamp"
    assert_no_text "Connect Hackatime to post devlogs"
  end
end
