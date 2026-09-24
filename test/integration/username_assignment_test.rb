# frozen_string_literal: true

require "test_helper"

class UsernameAssignmentTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  test "finishing onboarding books a name off the request cycle" do
    user = create_newcomer(onboarding_step: :first_project, name: "Bramric")

    assert_enqueued_with(job: AssignUsernameJob, args: [ { user_id: user.id } ]) do
      user.advance_onboarding!
    end

    perform_enqueued_jobs
    assert_equal "bramric", user.reload.username
  end

  test "the job never writes over a name somebody chose" do
    user = create_user(username: "corr")

    AssignUsernameJob.perform_now(user_id: user.id)

    assert_equal "corr", user.reload.username
  end

  test "two people finishing at once do not end up sharing a name" do
    first = create_user(name: "Bramric")
    second = create_user(name: "Bramric")

    AssignUsernameJob.perform_now(user_id: first.id)
    AssignUsernameJob.perform_now(user_id: second.id)

    assert_equal "bramric", first.reload.username
    assert_equal "bramric2", second.reload.username
  end

  test "an account that went away between enqueue and run is not an error" do
    assert_nothing_raised { AssignUsernameJob.perform_now(user_id: 0) }
  end

  test "the last screen of onboarding greets the claimed name and submits the finish" do
    user = create_newcomer(onboarding_step: :first_project, username: "bramric")
    sign_in_as(user)
    post accept_onboarding_path(step: "first_project")

    get onboarding_path(step: "first_project")

    assert_select ".scene[data-scene-submit-value=finish]"
    assert_select ".scene__line-body", text: /@bramric/
    assert_select ".scene__ask form#finish[action=?]", finish_onboarding_path(step: "first_project")
    assert_select "input[name=profile_public]", count: 0
  end

  test "finishing onboarding leaves the page public by default" do
    user = create_newcomer(onboarding_step: :first_project)
    sign_in_as(user)
    post accept_onboarding_path(step: "first_project")

    post finish_onboarding_path(step: "first_project")

    assert_predicate user.reload, :profile_public?
  end
end
