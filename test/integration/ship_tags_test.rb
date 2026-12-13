# frozen_string_literal: true

require "test_helper"

class ShipTagsTest < ActionDispatch::IntegrationTest
  test "shipping stores the platforms and ignores a posted type" do
    user = connected_user
    project = create_project(user: user, project_type: :software, platforms: [])
    sign_in_as(user)

    post ship_project_path(project),
         params: { project: { project_type: "hardware", platforms: %w[web linux], used_tutorial: "false" } }

    project.reload
    assert project.submitted?
    assert project.software?
    assert_equal %w[web linux], project.platforms
  end

  test "shipping without a type is turned back with the reason" do
    user = connected_user
    project = create_project(user: user, project_type: nil, platforms: [])
    sign_in_as(user)

    post ship_project_path(project), params: { project: { used_tutorial: "false" } }

    assert project.reload.draft?
    assert_match(/project type is needed to ship/i, flash[:alert])
  end

  test "the queue can be narrowed by type and by platform" do
    hardware = create_shipped_project(title: "Solder Station", project_type: :hardware, platforms: [])
    web = create_shipped_project(title: "Browser Game", project_type: :software, platforms: %w[web])
    linux = create_shipped_project(title: "Terminal Tool", project_type: :software, platforms: %w[linux])
    sign_in_as create_reviewer

    get review_root_path
    assert_select ".review-card h3", text: hardware.title
    assert_select ".review-card h3", text: web.title
    assert_select ".review-card h3", text: linux.title

    get review_root_path(type: "hardware")
    assert_select ".review-card h3", text: hardware.title
    assert_select ".review-card h3", text: web.title, count: 0
    assert_select "select#type option[selected][value=hardware]"

    get review_root_path(platform: "linux")
    assert_select ".review-card h3", text: linux.title
    assert_select ".review-card h3", text: web.title, count: 0
    assert_select ".review-card h3", text: hardware.title, count: 0

    get review_root_path(type: "software", platform: "web")
    assert_select ".review-card h3", text: web.title
    assert_select ".review-card h3", text: linux.title, count: 0
  end

  test "an unknown filter value is ignored rather than failing" do
    project = create_shipped_project
    sign_in_as create_reviewer

    get review_root_path(type: "firmware", platform: "amiga")

    assert_response :success
    assert_select ".review-card h3", text: project.title
  end
end

class ShipElsewhereTest < ActionDispatch::IntegrationTest
  test "the other-programmes answer is asked at ship time and shown to reviewers" do
    maker = connected_user(name: "Cornifer", email: "cornifer@example.com", username: "cornifer")
    project = create_project(user: maker)
    sign_in_as(maker)

    post ship_project_path(project), params: { project: { project_type: "software", platforms: [ "web" ],
                                                          submitted_elsewhere: "true", used_tutorial: "false",
                                                          elsewhere_programs: "Boba Drops" } }
    assert_equal true, project.reload.submitted_elsewhere
    assert_equal "Boba Drops", project.elsewhere_programs

    sign_in_as(create_reviewer(name: "Elderbug", email: "elderbug@example.com", username: "elderbug"))
    get review_project_path(project)
    assert_select "dt", text: "Also sent to"
    assert_select "dd", text: "Boba Drops"
  end

  test "shipping stores the tutorial links, dropping blank rows, and shows them to the reviewer" do
    maker = connected_user(name: "Sly", email: "sly@example.com", username: "sly")
    project = create_project(user: maker)
    sign_in_as(maker)

    post ship_project_path(project), params: { project: { project_type: "software", platforms: [ "web" ], used_tutorial: "true",
                                                          tutorial_links: [ "https://example.com/tutorial", "" ] } }
    assert_predicate project.reload, :submitted?
    assert_equal %w[https://example.com/tutorial], project.tutorial_links

    sign_in_as(create_reviewer(name: "Iselda", email: "iselda@example.com", username: "iselda"))
    get review_project_path(project)
    assert_select "dt", text: "Tutorial"
    assert_select "a[href='https://example.com/tutorial']"
  end

  test "a tutorial link that is not a URL does not ship" do
    maker = connected_user(name: "Tiso", email: "tiso@example.com", username: "tiso")
    project = create_project(user: maker)
    sign_in_as(maker)

    post ship_project_path(project), params: { project: { project_type: "software", platforms: [ "web" ], used_tutorial: "true",
                                                          tutorial_links: [ "javascript:alert(1)" ] } }
    assert_predicate project.reload, :draft?
    assert_match(/must be http/, flash[:alert])
  end

  test "a reship keeps the tutorial links and other programmes from earlier ships" do
    maker = connected_user(name: "Quirrel", email: "quirrel@example.com", username: "quirrel")
    project = create_shipped_project(user: maker, tutorial_links: [ "https://example.com/old-guide" ],
                                     submitted_elsewhere: true, elsewhere_programs: "Highway")
    project.reject!(reviewer: create_reviewer, reason: "Not yet.")
    sign_in_as(maker)

    get project_path(project)
    assert_select "#ship [data-ship-dialog-target='lockedTutorialLink']", text: /example.com\/old-guide/
    assert_select "#ship input[type=hidden][name='project[used_tutorial]'][value=true]"
    assert_select "#ship input[type=radio][name='project[used_tutorial]']", count: 0
    assert_select "#ship input[type=radio][name='project[submitted_elsewhere]']", count: 0
    assert_select "#ship input[name='project[elsewhere_programs]'][value='']"
    File.write(Rails.root.join("tmp/reship_locked_answers.html"), response.body)

    post ship_project_path(project), params: { project: { project_type: "software", platforms: [ "web" ],
                                                          reship_summary: "Added sound.", used_tutorial: "false",
                                                          tutorial_links: [ "https://example.com/new-guide" ],
                                                          submitted_elsewhere: "false", elsewhere_programs: "Boba Drops" } }
    project.reload
    assert_predicate project, :submitted?, flash[:alert]
    assert_equal %w[https://example.com/old-guide], project.tutorial_links
    assert_equal true, project.submitted_elsewhere
    assert_equal "Highway, Boba Drops", project.elsewhere_programs

    project.reject!(reviewer: create_reviewer, reason: "Still not yet.")
    record_check_run(project)
    post ship_project_path(project), params: { project: { project_type: "software", platforms: [ "web" ],
                                                          reship_summary: "Added music.", used_tutorial: "true",
                                                          tutorial_links: [ "https://example.com/new-guide" ] } }
    assert_predicate project.reload, :submitted?, flash[:alert]
    assert_equal %w[https://example.com/old-guide https://example.com/new-guide], project.tutorial_links
    assert_equal "Highway, Boba Drops", project.elsewhere_programs

    project.reject!(reviewer: create_reviewer, reason: "One more.")
    project.update_columns(elsewhere_programs: "x" * 498)
    record_check_run(project)
    get project_path(project)
    assert_select "#ship input[name='project[elsewhere_programs]']", count: 0
    post ship_project_path(project), params: { project: { project_type: "software", platforms: [ "web" ],
                                                          reship_summary: "Added saves." } }
    assert_predicate project.reload, :submitted?, flash[:alert]
  end

  test "saying yes without naming the programme does not ship" do
    maker = connected_user(name: "Hornet", email: "hornet@example.com", username: "hornet")
    project = create_project(user: maker)
    sign_in_as(maker)

    post ship_project_path(project), params: { project: { project_type: "software", platforms: [ "web" ], used_tutorial: "false",
                                                          submitted_elsewhere: "true", elsewhere_programs: "" } }
    assert_predicate project.reload, :draft?
    assert_match(/Elsewhere programs is needed/, flash[:alert])
  end
end
