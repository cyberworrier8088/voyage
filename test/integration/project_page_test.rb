# frozen_string_literal: true

require "test_helper"

class ProjectPageTest < ActionDispatch::IntegrationTest
  setup do
    @owner = create_user(username: "bramric")
    @project = create_shipped_project(user: @owner)
    @project.approve!(reviewer: create_reviewer, message: "Good.", justification: "Checks out.")
    @project.reload
  end

  test "an approved project renders for a stranger, signed out" do
    get project_path(@project)
    assert_response :success
    assert_includes response.body, @project.title
  end

  test "a pending submission renders too, without its review state" do
    pending = create_shipped_project(user: @owner)
    create_devlog(pending, body: "Wired the ledger up to the coins page and fixed the streak count.")
    pending.devlogs.sole.update!(status: :rejected, review_note: "Not enough here.")

    get project_path(pending)
    assert_response :success
    assert_select ".devlog-body", text: /Wired the ledger/
    assert_select "main", text: /Not enough here|Rejected|Submitted|Pending/, count: 0
  end

  test "the public page lists devlogs newest first" do
    project = create_shipped_project(user: @owner)
    create_devlog(project, body: "The older write-up about the first map and its region pins.")
    create_devlog(project, body: "The newer write-up about the second map and its region pins.")
      .update_column(:created_at, 1.hour.from_now)

    get project_path(project)
    bodies = css_select(".devlog-body").map(&:text)
    assert_match(/newer write-up/, bodies.first)
    assert_match(/older write-up/, bodies.last)
  end

  test "the screenshot is served as a resized webp, not the upload" do
    get project_path(@project)
    src = css_select(".project-page img[alt^='Screenshot of']").first["src"]
    assert_match %r{/rails/active_storage/representations/}, src

    get src
    follow_redirect! while response.redirect?
    assert_response :success
    assert_equal "image/webp", response.media_type
    File.binwrite(Rails.root.join("tmp/screenshots/screenshot_card.webp"), response.body)
  end

  test "on a public storage service the screenshot links straight to storage once its variant exists" do
    service = ActiveStorage::Blob.service
    service.define_singleton_method(:public?) { true }
    service.define_singleton_method(:url) { |key, **| "https://storage.test/#{key}" }
    begin
      get project_path(@project)
      assert_match %r{/rails/active_storage/representations/},
        css_select(".project-page img[alt^='Screenshot of']").first["src"]

      @project.screenshot.variant(:card).processed
      get project_path(@project)
      src = css_select(".project-page img[alt^='Screenshot of']").first["src"]
      assert_equal "https://storage.test/#{@project.screenshot.variant(:card).key}", src

      File.write(Rails.root.join("tmp/screenshots/screenshot_direct_src.txt"), src)
    ensure
      service.singleton_class.remove_method(:public?, :url)
    end
  end

  test "the old profile-nested address redirects permanently to the project page" do
    get "/u/bramric/p/#{@project.id}"
    assert_redirected_to project_path(@project)
    assert_response :moved_permanently
  end

  test "the owner gets their own page, a stranger the public one, at the same address" do
    project = create_shipped_project(user: @owner)
    devlog = create_devlog(project)

    sign_in_as @owner
    get project_path(project)
    assert_select ".devlog-card", count: 0
    assert_select "#history"

    sign_in_as create_user(username: "cornifer")
    get project_path(project)
    assert_select "##{dom_id(devlog)}.devlog-card form[action=?]", devlog_comments_path(devlog)
  end

  test "the owner can switch to the public view and back" do
    project = create_shipped_project(user: @owner)
    devlog = create_devlog(project)
    stranger = create_user(username: "cornifer")
    devlog.devlog_comments.create!(author: stranger, body: "Love the map pins.")

    sign_in_as @owner
    get project_path(project)
    assert_select "a.project-public-view[href=?]", project_path(project, view: "public")
    assert_select ".devlog-body", text: /Love the map pins/, count: 0

    get project_path(project, view: "public")
    assert_response :success
    assert_select ".project-preview-note", text: /how other people see/
    assert_select "a.project-owner-view[href=?]", project_path(project)
    assert_select "##{dom_id(devlog)}.devlog-card .devlog-body", text: /Love the map pins/
    assert_select "#history", count: 0

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/project_public_view.html"), response.body)
  end

  test "a stranger passing the public view param gets the normal public page" do
    sign_in_as create_user(username: "cornifer")
    get project_path(@project, view: "public")
    assert_response :success
    assert_select ".project-preview-note", count: 0
    assert_select ".project-owner-view", count: 0
  end
end
