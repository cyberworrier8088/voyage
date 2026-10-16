# frozen_string_literal: true

require "application_system_test_case"

class ReviewQueueTest < ApplicationSystemTestCase
  test "a reviewer sorts and groups the queue from the filter bar" do
    { "Lamp controller" => [ 6, :hardware ], "Pixel editor" => [ 2, :software ],
      "Chess clock" => [ 11, :software ] }.each do |title, (hours, type)|
      project = create_shipped_project(title: title, project_type: type, platforms: type == :software ? %w[web] : [])
      project.hackatime_links.create!(hackatime_project_name: title.parameterize, counted_seconds: hours * 3600)
    end
    reshipped = Project.find_by!(title: "Pixel editor")
    reshipped.events.create!(actor: reshipped.user, kind: :reshipped, visibility: :shared)
    sign_in_as create_reviewer

    visit review_root_path
    find("summary", text: "Filters").click
    select "Most hours", from: "Sort"
    assert_current_path(/sort=most_hours/)
    find("summary", text: "Filters").click
    select "Type", from: "Group by"
    assert_current_path(/group=type/)

    assert_selector "summary", text: "Filters · 2"
    assert_selector "tr.table__group th", text: "Software"
    assert_selector "tbody td", text: /reship/
    titles = all("tbody td:nth-child(2) a.link").map(&:text)
    assert_equal [ "Chess clock", "Pixel editor", "Lamp controller" ], titles
    screenshot "review_queue_grouped"

    page.driver.browser.manage.window.resize_to(MobileViewport::WIDTH, MobileViewport::HEIGHT)
    assert_operator page.evaluate_script("document.documentElement.scrollWidth - window.innerWidth"), :<=, 0
    page.execute_script("document.querySelector('.stat-filters').scrollIntoView()")
    screenshot "review_queue_grouped_mobile"
  end
end
