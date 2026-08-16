# frozen_string_literal: true

require "test_helper"

class UsernameAssignmentTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  test "finishing onboarding books a name off the request cycle" do
    user = create_newcomer(onboarding_step: :first_project, character_name: "Bramric")

    assert_enqueued_with(job: AssignUsernameJob, args: [ { user_id: user.id } ]) do
      user.advance_onboarding!
    end

    perform_enqueued_jobs
    assert_equal "bramric", user.reload.username
  end

  test "the job never writes over a name somebody chose" do
    user = create_user(username: "corr", character_name: "Bramric")

    AssignUsernameJob.perform_now(user_id: user.id)

    assert_equal "corr", user.reload.username
  end

  test "two people finishing at once do not end up sharing a name" do
    first = create_user(character_name: "Bramric")
    second = create_user(character_name: "Bramric")

    AssignUsernameJob.perform_now(user_id: first.id)
    AssignUsernameJob.perform_now(user_id: second.id)

    assert_equal "bramric", first.reload.username
    assert_equal "bramric2", second.reload.username
  end

  test "an account that went away between enqueue and run is not an error" do
    assert_nothing_raised { AssignUsernameJob.perform_now(user_id: 0) }
  end

  # Public by default is only honest if the box was in front of them.
  test "the last screen of onboarding offers the page and its opt-out" do
    user = create_newcomer(onboarding_step: :first_project, character_name: "Bramric")
    sign_in_as(user)
    post accept_onboarding_path(step: "first_project")

    get onboarding_path(step: "first_project")

    assert_select "input[type=checkbox][name=profile_public][checked]"
    assert_select "input[type=hidden][name=profile_public][value='0']"
  end

  test "unticking it on onboarding means no page" do
    user = create_newcomer(onboarding_step: :first_project, character_name: "Bramric")
    sign_in_as(user)
    post accept_onboarding_path(step: "first_project")

    post finish_onboarding_path(step: "first_project"), params: { profile_public: "0" }

    assert_not user.reload.profile_public?
  end
end
