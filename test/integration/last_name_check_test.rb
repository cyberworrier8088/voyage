# frozen_string_literal: true

require "test_helper"

class LastNameCheckTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(first_name: "Ada", last_name: "L")
    sign_in_as @user
  end

  test "the banner and its dialog are on every page" do
    get projects_path

    assert_response :success
    assert_select ".verify-banner", text: /last name.*single letter/i
    assert_select "dialog.gate:not([open])", text: /real last name/i
  end

  test "a full last name shows no banner" do
    sign_in_as create_user(last_name: "Lovelace")
    get projects_path

    assert_select ".verify-banner", count: 0
  end

  test "shipping is refused with a pointer at the banner" do
    project = create_project(user: @user)

    post ship_project_path(project)

    assert_redirected_to project_path(project)
    assert_match(/full last name/i, flash[:alert])
    assert project.reload.draft?
  end

  test "the project page says why the submit button is missing" do
    project = create_project(user: @user)

    get project_path(project)

    assert_select ".project-ship[aria-disabled=true]", count: 1
    assert_select "#ship-blockers", text: /personal details/i
    assert_select "body", text: /until it's your full name/i
  end

  test "the next sign-in with a full name clears it" do
    sign_in_as @user, family_name: "Lovelace"
    get projects_path

    assert_select ".verify-banner", count: 0
    assert @user.reload.can_ship?
  end
end
