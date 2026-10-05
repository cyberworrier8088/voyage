# frozen_string_literal: true

require "test_helper"

class ReviewHoursTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @project = create_shipped_project(hackatime_names: %w[alpha])
    record_ship_hours(@project, seconds: 12 * 3600, ai_seconds: 3 * 3600)
    @reviewer = create_reviewer
    sign_in_as @reviewer
  end

  def approve(**hours)
    post review_project_decision_path(@project), params: {
      review_decision: { verdict: "approve", message: "Approved.",
                         justification: "Commits check out.",
                         technical_features: "A parser." }.merge(hours)
    }
  end

  def last_review = @project.hour_reviews.newest_first.first

  test "the reviewer's alternate tracking answer is kept on the round" do
    approve(alternate_tracking: "Lapse timelapses, about 6h.")
    assert_equal "Lapse timelapses, about 6h.", last_review.alternate_tracking
  end

  test "an approval needs the tracking method when nothing is on Hackatime" do
    @project = create_shipped_project
    approve
    assert_response :unprocessable_entity
    assert_select "body", text: /alternative hour justification must be listed/

    approve(alternate_tracking: "Lapse only.")
    assert_redirected_to review_project_path(@project)
    assert_equal "Lapse only.", last_review.alternate_tracking
  end

  test "an approval waits until the ship's hours have been fetched" do
    @project = create_shipped_project(hackatime_names: %w[alpha])
    approve
    assert_response :unprocessable_entity
    assert_select "body", text: /have not been fetched/

    @project.current_ship_snapshot.update!(fetch_error: "Hackatime request failed")
    approve
    assert_select "body", text: /Hackatime request failed/

    record_ship_hours(@project, seconds: 3600)
    approve
    assert_redirected_to review_project_path(@project)
    assert_equal 1.0, last_review.approved_hours
  end

  test "a reviewer can fetch the hours again for the same window" do
    snapshot = @project.current_ship_snapshot
    @project.user.update!(hackatime_user_id: "42", hackatime_access_token: "tok",
                          hackatime_token_expires_at: 1.hour.from_now)
    stub = stub_request(:get, %r{/api/v1/users/42/stats})
           .with(query: hash_including("start_date" => snapshot.window_start_at.utc.iso8601,
                                       "end_date" => snapshot.window_end_at.utc.iso8601))
           .to_return(status: 200, headers: { "Content-Type" => "application/json" },
                      body: { total_seconds: 1800 }.to_json)

    post fetch_hours_review_project_path(@project)

    assert_redirected_to review_project_path(@project)
    assert_requested stub, times: 2
    assert_equal 1800, snapshot.reload.tracked_seconds
    assert_equal 1800, snapshot.ai_seconds
  end

  test "the box arrives pre-filled with the reduced figure" do
    get review_project_path(@project)

    assert_select "input[name='review_decision[approved_hours]'][value='10.0']"
  end

  test "approving takes the reduced figure without anyone typing anything" do
    approve

    assert_equal 10.0, last_review.approved_hours
    assert_equal 3.0, last_review.ai_hours
    assert last_review.ai_reduced
  end

  test "the hours and the reasoning land in the review history" do
    approve

    entry = @project.events.where(kind: :hours).sole

    assert_equal "internal", entry.visibility
    assert_equal @reviewer, entry.actor
    assert_match(/Approved for 10.0h of 12.0h/, entry.body)
    assert_match(/counted at a third/, entry.body)
  end

  test "moving the hours without a line saying why is refused" do
    approve(approved_hours: "4")

    assert_response :unprocessable_content
    assert_not @project.reload.approved?
    assert_select "body", text: /needed when the approved hours are changed/
  end

  test "moving the hours with a line saying why is kept" do
    approve(approved_hours: "4", hours_justification: "Six hours is the same file open.")

    assert @project.reload.approved?
    assert_equal 4.0, last_review.approved_hours
    assert last_review.adjusted?
    assert_match(/Adjusted from 10.0h: Six hours/, @project.events.where(kind: :hours).sole.body)
  end

  test "switching the reduction off counts the AI hours in full and needs a line" do
    approve(ai_reduced: "0")

    assert_response :unprocessable_content

    approve(ai_reduced: "0", approved_hours: "12",
            hours_justification: "Pair-programmed, the AI time is real work.")

    assert_equal 12.0, last_review.approved_hours
    assert_not last_review.ai_reduced
  end

  test "shipping records the window and fetches it so a reviewer reads the hours as at hand-in" do
    project = create_project(user: create_user, hackatime_names: %w[alpha])

    assert_enqueued_with job: ShipSnapshotFetchJob do
      project.ship!(actor: project.user)
    end

    snapshot = project.reload.current_ship_snapshot
    assert_equal %w[alpha], snapshot.link_names
    assert_equal project.shipped_at, snapshot.window_end_at
    assert_not snapshot.fetched?
  end

  test "hours beyond what was tracked are refused" do
    approve(approved_hours: "40", hours_justification: "Generous.")

    assert_response :unprocessable_content
    assert_select "body", text: /more than the 12.0h tracked/
  end

  test "a reship is only reviewed for the hours nobody has reviewed yet" do
    record_ship_hours(@project, seconds: 45 * 3600)
    approve(approved_hours: "30", hours_justification: "15h is not in the commits.")

    @project.reload.ship!(actor: @project.user)
    record_ship_hours(@project, seconds: 15 * 3600)

    get review_project_path(@project)

    assert_select "input[name='review_decision[approved_hours]'][value='15.0']"

    approve

    assert_equal 45.0, @project.reload.approved_hours
    assert_equal [ 30.0, 15.0 ], @project.hour_reviews.order(:created_at).map(&:approved_hours)
  end

  test "a rejection needs no internal note, approves no hours and exports nothing" do
    post review_project_decision_path(@project), params: {
      review_decision: { verdict: "reject", message: "The demo link is dead." }
    }

    assert_redirected_to review_project_path(@project)
    assert @project.reload.rejected?
    assert_empty @project.hour_reviews
    assert_no_enqueued_jobs only: YswsExportJob
  end

  test "the page opens on the approval, and the hours box is hidden and off for any other kind" do
    get review_project_path(@project)
    assert_select "select[name=review_kind] option[selected][value=approve]"
    assert_select "[data-review-form-target='hours']:not([hidden])"

    get review_project_path(@project, review_kind: "comment")
    assert_select "[data-review-form-target='hours'][hidden]"
    assert_select "input[disabled][name='review_decision[approved_hours]']"
    assert_select "input[disabled][name='review_decision[ai_reduced]']"
  end

  test "the hours sit beside the dropdown and post with the decision form" do
    get review_project_path(@project)

    assert_select "form#review_decision_form"
    assert_select "input[name='review_decision[approved_hours]'][form='review_decision_form']"
    assert_select "input[name='review_decision[ai_reduced]'][form='review_decision_form']"
  end

  test "the sidebar names the person; only an admin also sees their status and Slack id" do
    @project.user.update!(slack_id: "U0DEADBEEF", verification_status: "verified")

    get review_project_path(@project)
    assert_select ".review-card", text: /U0DEADBEEF/, count: 0

    sign_in_as create_user(admin: true)
    get review_project_path(@project)

    assert_select ".review-card p", html: /verified.*\(U0DEADBEEF\)/m
    assert_select ".review-card", text: /Counting from|Created/, count: 0
  end

  test "the internal tick sits beside the dropdown and posts with the comment form" do
    get review_project_path(@project)

    assert_select "input[type=checkbox][name=?][form=?]", "project_event[internal]",
                  "review_comment_form"
    assert_select "form#review_comment_form"
    assert_select "span", text: /forwarded to the participant/, count: 0
  end

  test "the pre-filled hours are approved even when they round past the window" do
    record_ship_hours(@project, seconds: 111_900)

    approve(approved_hours: "31.1")

    assert_redirected_to review_project_path(@project)
    assert_equal 111_900, last_review.approved_seconds
  end

  test "the pre-filled hours need no justification when they round down" do
    record_ship_hours(@project, seconds: 6_979)

    approve(approved_hours: "1.9")

    assert_redirected_to review_project_path(@project)
    assert_equal 6_979, last_review.approved_seconds
    assert_not last_review.adjusted?
  end

  test "past reviews keep the hours each ship was decided on and the totals across ships" do
    approve(approved_hours: "10.0")
    @project.reload.update!(status: :draft)
    @project.ship!(actor: @project.user)
    record_ship_hours(@project, seconds: 20 * 3600)

    get review_project_path(@project)

    assert_select "[role=tab]", text: "Past reviews"
    assert_select ".review-past [data-ship='1']" do
      assert_select "td", text: "Approved"
      assert_select "td", text: "12.0h"
      assert_select "td", text: "10.0h"
    end
    assert_select ".review-past [data-ship='2']", count: 0
    assert_select ".review-past dd", text: "10.0h"

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/review_past_reviews.html"), response.body)
  end

  test "past reviews list the participant's other decided projects" do
    other = create_shipped_project(user: @project.user, title: "Lantern Kit")
    other.reject!(reviewer: @reviewer, reason: "The demo link is dead.")

    get review_project_path(@project)

    assert_select ".review-past a", text: "Lantern Kit"
    assert_select ".review-past td", text: "Rejected"
  end
end
