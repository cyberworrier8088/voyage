# frozen_string_literal: true

require "test_helper"

class ShipTagsTest < ActionDispatch::IntegrationTest
  test "the type is set on the project form and the ship dialog only asks for platforms" do
    user = create_user
    project = create_project(user: user, project_type: nil, platforms: [])
    sign_in_as(user)

    get project_path(project)
    assert_select "a.project-ship[href='#ship']", count: 0
    assert_select "p", text: /Needs a project type before you can ship/

    get edit_project_path(project)
    assert_select "input[type=radio][name='project[project_type]']", count: 2
    patch project_path(project), params: { project: { project_type: "software",
                                                      hackatime_project_names: project.hackatime_links.map(&:hackatime_project_name) } }
    assert project.reload.software?

    get project_path(project)
    assert_select "a.project-ship[href='#ship']"
    assert_select "#ship form[action=?]", ship_project_path(project)
    assert_select "#ship input[name='project[project_type]']", count: 0
    assert_select "input[type=checkbox][name='project[platforms][]']", count: Project::PLATFORMS.size
  end

  test "shipping stores the platforms and ignores a posted type" do
    user = create_user
    project = create_project(user: user, project_type: :software, platforms: [])
    sign_in_as(user)

    post ship_project_path(project),
         params: { project: { project_type: "hardware", platforms: %w[web linux] } }

    project.reload
    assert project.submitted?
    assert project.software?
    assert_equal %w[web linux], project.platforms
  end

  test "shipping without a type is turned back with the reason" do
    user = create_user
    project = create_project(user: user, project_type: nil, platforms: [])
    sign_in_as(user)

    post ship_project_path(project)

    assert project.reload.draft?
    assert_match(/project type is needed to ship/i, flash[:alert])
  end

  test "a hardware reship dialog has no platforms to pick" do
    user = create_user
    project = create_shipped_project(user: user, project_type: :hardware, platforms: [])
    project.reject!(reviewer: create_reviewer, reason: "Not yet.")
    sign_in_as(user)

    get project_path(project)

    assert_select "#ship form"
    assert_select "input[name='project[platforms][]']", count: 0
    assert_select ".project-status", text: /Hardware/
  end

  test "the queue can be narrowed by type and by platform" do
    hardware = create_shipped_project(title: "Solder Station", project_type: :hardware, platforms: [])
    web = create_shipped_project(title: "Browser Game", project_type: :software, platforms: %w[web])
    linux = create_shipped_project(title: "Terminal Tool", project_type: :software, platforms: %w[linux])
    sign_in_as create_reviewer

    get review_root_path
    assert_select "a", text: hardware.title
    assert_select "a", text: web.title
    assert_select "a", text: linux.title

    get review_root_path(type: "hardware")
    assert_select "a", text: hardware.title
    assert_select "a", text: web.title, count: 0
    assert_select "select#type option[selected][value=hardware]"

    get review_root_path(platform: "linux")
    assert_select "a", text: linux.title
    assert_select "a", text: web.title, count: 0
    assert_select "a", text: hardware.title, count: 0

    get review_root_path(type: "software", platform: "web")
    assert_select "a", text: web.title
    assert_select "a", text: linux.title, count: 0
  end

  test "an unknown filter value is ignored rather than failing" do
    project = create_shipped_project
    sign_in_as create_reviewer

    get review_root_path(type: "firmware", platform: "amiga")

    assert_response :success
    assert_select "a", text: project.title
  end
end

class ShipElsewhereTest < ActionDispatch::IntegrationTest
  test "the other-programmes answer is asked at ship time and shown to reviewers" do
    maker = create_user(name: "Cornifer", email: "cornifer@example.com", username: "cornifer")
    project = create_project(user: maker)
    sign_in_as(maker)

    post ship_project_path(project), params: { project: { project_type: "software", platforms: [ "web" ],
                                                          submitted_elsewhere: "true",
                                                          elsewhere_programs: "Boba Drops" } }
    assert_equal true, project.reload.submitted_elsewhere
    assert_equal "Boba Drops", project.elsewhere_programs

    sign_in_as(create_reviewer(name: "Elderbug", email: "elderbug@example.com", username: "elderbug"))
    get review_project_path(project)
    assert_select "dt", text: "Also sent to"
    assert_select "dd", text: "Boba Drops"
  end

  test "shipping stores the tutorial links, dropping blank rows, and shows them to the reviewer" do
    maker = create_user(name: "Sly", email: "sly@example.com", username: "sly")
    project = create_project(user: maker)
    sign_in_as(maker)

    post ship_project_path(project), params: { project: { project_type: "software", platforms: [ "web" ],
                                                          tutorial_links: [ "https://example.com/tutorial", "" ] } }
    assert_predicate project.reload, :submitted?
    assert_equal %w[https://example.com/tutorial], project.tutorial_links

    sign_in_as(create_reviewer(name: "Iselda", email: "iselda@example.com", username: "iselda"))
    get review_project_path(project)
    assert_select "dt", text: "Tutorial"
    assert_select "a[href='https://example.com/tutorial']"
  end

  test "a tutorial link that is not a URL does not ship" do
    maker = create_user(name: "Tiso", email: "tiso@example.com", username: "tiso")
    project = create_project(user: maker)
    sign_in_as(maker)

    post ship_project_path(project), params: { project: { project_type: "software", platforms: [ "web" ],
                                                          tutorial_links: [ "javascript:alert(1)" ] } }
    assert_predicate project.reload, :draft?
  end

  test "saying yes without naming the programme does not ship" do
    maker = create_user(name: "Hornet", email: "hornet@example.com", username: "hornet")
    project = create_project(user: maker)
    sign_in_as(maker)

    post ship_project_path(project), params: { project: { project_type: "software", platforms: [ "web" ],
                                                          submitted_elsewhere: "true", elsewhere_programs: "" } }
    assert_predicate project.reload, :draft?
  end
end
