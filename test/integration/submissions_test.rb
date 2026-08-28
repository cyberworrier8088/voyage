# frozen_string_literal: true

require "test_helper"

class SubmissionsTest < ActionDispatch::IntegrationTest
  test "a user submits a project end to end" do
    user = create_user
    # A first project's flow (walkthrough, lands on the map) is covered
    # separately in first_project_test.rb — this one isn't the first.
    create_project(user: user)
    sign_in_as(user)

    assert_difference "Project.count", 1 do
      post projects_path, params: {
        project: {
          title: "Lantern",
          description: "A little light in the dark.",
          screenshot: screenshot_upload,
          repo_url: "https://github.com/me/lantern"
        }
      }
    end

    project = Project.last

    assert_redirected_to project_path(project)
    assert project.screenshot.attached?
    follow_redirect!

    assert_response :success
    assert_select "h1", text: /Lantern/
  end

  test "a submission without an image is rejected" do
    sign_in_as(create_user)

    assert_no_difference "Project.count" do
      post projects_path, params: {
        project: { title: "No picture", description: "Nope",
                   screenshot: screenshot_upload(filename: "not_an_image.txt", type: "text/plain") }
      }
    end

    assert_response :unprocessable_content
    assert_select "body", text: /must be an image/
  end

  # Both demo and repo links are required at ship time, not draft time.
  test "a draft missing a link cannot be shipped" do
    user = create_user
    project = create_project(user: user, demo_url: "")
    sign_in_as(user)

    post ship_project_path(project)

    assert project.reload.draft?
    assert_nil project.shipped_at
    assert_match(/demo url is needed to ship/i, flash[:alert])
  end

  test "the page asks for the missing link instead of offering to ship" do
    user = create_user
    project = create_project(user: user, repo_url: "")
    sign_in_as(user)

    get project_path(project)

    assert_response :success
    assert_select ".project-ship", count: 0
    assert_select "body", text: /Needs a repository URL before you can submit/
    assert_select "a[href=?]", edit_project_path(project)
  end

  test "a draft with both links ships" do
    user = create_user
    project = create_project(user: user)
    sign_in_as(user)

    get project_path(project)
    assert_select ".project-ship"

    post ship_project_path(project)

    assert project.reload.submitted?
  end

  test "the pages a signed-in user needs all render" do
    user = create_user
    project = create_project(user: user, hackatime_names: %w[alpha])
    sign_in_as(user)

    [ projects_path, new_project_path, project_path(project), edit_project_path(project) ].each do |path|
      get path
      assert_response :success, "#{path} did not render"
    end
  end

  # Regression guard: nested <form> tags get silently mis-parsed (the browser
  # drops the inner start tag and closes the outer form early), which once
  # left the Submit button belonging to no form at all, with no error shown.
  test "no page nests a form inside another form" do
    user = create_user
    project = create_project(user: user, hackatime_names: %w[alpha])
    sign_in_as(user)

    [ root_path, projects_path, new_project_path,
      project_path(project), edit_project_path(project) ].each do |path|
      get path

      assert_select "form form", count: 0, message: "#{path} nests a form inside a form"
    end
  end

  # These buttons sit outside the submission form and reach it via form=id.
  test "the buttons hoisted out of the submission form still have their forms" do
    user = create_user
    project = create_project(user: user)
    sign_in_as(user)

    get edit_project_path(project)

    assert_select "button[form=?][type=submit]", HackatimePickerComponent::CONNECT_FORM_ID
    assert_select "form##{HackatimePickerComponent::CONNECT_FORM_ID}[action=?]",
                  auth_request_path(provider: "hackatime")

    assert_select "button[form=?][type=submit]", "withdraw_project"
    assert_select "form#withdraw_project[action=?]", project_path(project) do
      assert_select "input[name=_method][value=?]", "delete"
    end
  end

  # --- Lock ------------------------------------------------------------

  test "a locked round blocks the participant create and edit routes" do
    user = create_user
    project = create_project(user: user)
    sign_in_as(user)
    Setting.lock!("The gates are locked.")

    assert_no_difference "Project.count" do
      post projects_path, params: {
        project: { title: "Late", description: "Too late", screenshot: screenshot_upload }
      }
    end

    assert_redirected_to projects_path

    get new_project_path

    assert_redirected_to projects_path

    patch project_path(project), params: { project: { title: "Sneaky" } }

    assert_redirected_to projects_path
    assert_equal "A Thing", project.reload.title

    delete project_path(project)

    assert_redirected_to projects_path
    assert Project.exists?(project.id)
  end

  test "a locked round still lets participants read their submissions" do
    user = create_user
    project = create_project(user: user)
    sign_in_as(user)
    Setting.lock!

    get projects_path

    assert_response :success

    get project_path(project)

    assert_response :success
  end

  test "an admin can still edit a submission while the round is locked" do
    project = create_project
    sign_in_as(create_user(admin: true))
    Setting.lock!

    patch admin_project_path(project), params: { project: { title: "Reviewer fix" } }

    assert_redirected_to admin_project_path(project)
    assert_equal "Reviewer fix", project.reload.title
  end

  test "an admin locks and unlocks submissions from the panel" do
    sign_in_as(create_user(admin: true))

    post lock_admin_settings_path, params: { locked_message: "Round over." }

    assert Setting.current.submissions_locked?
    assert_equal "Round over.", Setting.current.locked_message

    post unlock_admin_settings_path

    assert_not Setting.current.submissions_locked?
    assert_nil Setting.current.locked_message
  end

  test "an admin sets the program-wide default start date" do
    sign_in_as(create_user(admin: true))

    patch admin_settings_path, params: { setting: { default_hackatime_start_on: "2026-06-15" } }

    assert_equal Date.new(2026, 6, 15), Setting.current.default_hackatime_start_on
  end

  # --- Hackatime links --------------------------------------------------

  test "checked hackatime names become links, unchecked ones are removed" do
    user = connected_user
    sign_in_as(user)
    stub_hackatime_projects([ { name: "alpha", total_seconds: 3600 }, { name: "beta", total_seconds: 60 } ])
    stub_hackatime_hours(3660)

    # The refresh runs in a job now, so the hours land when it does.
    perform_enqueued_jobs do
      post projects_path, params: {
        project: { title: "Linked", description: "d", screenshot: screenshot_upload,
                   hackatime_project_names: [ "", "alpha", "beta" ] }
      }
    end

    project = Project.last

    assert_equal %w[alpha beta], project.hackatime_links.map(&:hackatime_project_name).sort
    assert_equal 3660, project.counted_seconds

    patch project_path(project), params: {
      project: { hackatime_project_names: [ "", "alpha" ] }
    }

    assert_equal %w[alpha], project.reload.hackatime_links.map(&:hackatime_project_name)
  end

  test "unticking every box clears the links" do
    user = create_user
    project = create_project(user: user, hackatime_names: %w[alpha])
    sign_in_as(user)

    patch project_path(project), params: { project: { hackatime_project_names: [ "" ] } }

    assert_empty project.reload.hackatime_links
  end

  test "the form still renders when Hackatime is unreachable" do
    user = connected_user
    sign_in_as(user)
    stub_request(:get, %r{/api/v1/authenticated/projects}).to_return(status: 500)

    get new_project_path

    assert_response :success
  end

  test "refreshing pulls fresh numbers" do
    user = connected_user
    project = create_project(user: user, hackatime_names: %w[alpha])
    sign_in_as(user)

    stub_hackatime_projects([ { name: "alpha", total_seconds: 7200 } ])
    stub_hackatime_hours(7200)

    post refresh_project_path(project)

    assert_redirected_to project_path(project)
    assert_equal 7200, project.reload.counted_seconds
  end
end
