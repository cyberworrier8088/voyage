# frozen_string_literal: true

require "application_system_test_case"

class ProjectOutcomeMobileTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, options: { name: :project_outcome_chrome }

  teardown { page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride") }

  test "on a phone the reviewer's feedback shows above the screenshot on a rejected project" do
    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: MobileViewport::WIDTH, height: MobileViewport::HEIGHT,
                                    deviceScaleFactor: 1, mobile: true)
    project = create_shipped_project(title: "Map Inks")
    project.reject!(reviewer: create_reviewer, reason: "The demo link 404s. Please fix it and reship.")
    sign_in_as project.user

    visit project_path(project)
    feedback = find(".outcome", text: "The demo link 404s")
    sheet = find(".project-sheet")
    screenshot "project-outcome/rejected-390"

    assert_operator feedback.rect.y, :<, sheet.rect.y
    assert_operator feedback.rect.y + feedback.rect.height, :<=, MobileViewport::HEIGHT
    assert_no_text "See the project for feedback"
  end
end
