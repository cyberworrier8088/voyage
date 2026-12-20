# frozen_string_literal: true

require "test_helper"

class HackatimeCaseVariantNamesTest < ActionDispatch::IntegrationTest
  test "an admin can link two Hackatime projects whose names differ only by case, and each keeps its own time" do
    owner = connected_user
    project = create_project(user: owner, hackatime_names: [ "Alpha Build" ])
    sign_in_as create_user(admin: true)

    stub_hackatime_projects([ { name: "Alpha Build", total_seconds: 3 * 3600 },
                              { name: "alpha build", total_seconds: 1800 } ])
    stub_hackatime_hours(3 * 3600 + 1800)

    perform_enqueued_jobs do
      patch admin_project_path(project), params: {
        project: { hackatime_project_names: [ "Alpha Build", "alpha build" ] }
      }
    end

    assert_redirected_to admin_project_path(project)
    links = project.reload.hackatime_links.index_by(&:hackatime_project_name)
    assert_equal 3 * 3600, links.fetch("Alpha Build").counted_seconds
    assert_equal 1800, links.fetch("alpha build").counted_seconds
    assert_equal 3 * 3600 + 1800, project.counted_seconds

    get admin_project_path(project)
    assert_response :success
    File.write(Rails.root.join("tmp/screenshots/hackatime_case_variant_names.html"), response.body)
  end

  test "the same name in different case can be linked to two different projects of one member" do
    owner = connected_user
    first = create_project(user: owner, title: "First", hackatime_names: [ "Alpha Build" ])
    second = create_project(user: owner, title: "Second", hackatime_names: [ "Beta" ])
    sign_in_as create_user(admin: true)

    patch admin_project_path(second), params: {
      project: { hackatime_project_names: [ "Beta", "alpha build" ] }
    }

    assert_redirected_to admin_project_path(second)
    assert_equal [ "alpha build", "Beta" ].sort, second.reload.hackatime_links.map(&:hackatime_project_name).sort
    assert_equal [ "Alpha Build" ], first.reload.hackatime_links.map(&:hackatime_project_name)
  end

  test "a link whose name matches two Hackatime projects only by case counts nothing rather than both" do
    owner = connected_user
    project = create_project(user: owner, hackatime_names: [ "ALPHA BUILD" ])

    stub_hackatime_projects([ { name: "Alpha Build", total_seconds: 3600 },
                              { name: "alpha build", total_seconds: 1800 } ])
    stub_hackatime_hours(5400)

    HackatimeRefreshJob.perform_now(project.id)

    assert_equal 0, project.reload.hackatime_links.sole.counted_seconds
    assert project.hackatime_links.sole.counted_at.present?
  end
end
