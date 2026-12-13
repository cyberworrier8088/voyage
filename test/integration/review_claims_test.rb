# frozen_string_literal: true

require "test_helper"

class ReviewClaimsTest < ActionDispatch::IntegrationTest
  setup do
    @project = create_shipped_project
    @next = create_shipped_project
    @reviewer = create_reviewer(name: "Elderbug")
    @other = create_reviewer(name: "Iselda")
    sign_in_as @reviewer
  end

  test "opening a submission claims it for half an hour" do
    freeze_time do
      get review_project_path(@project)

      @project.reload
      assert_equal @reviewer, @project.claimed_by
      assert_equal 30.minutes.from_now, @project.claimed_until
      assert_select "p", text: "Yours for 30 more minutes."
    end
  end

  test "another reviewer sees the claim and does not take it over" do
    get review_project_path(@project)

    sign_in_as @other
    get review_project_path(@project)

    assert_equal @reviewer, @project.reload.claimed_by
    assert_select ".review-decision", text: /Elderbug is reviewing this for 30 more minutes\./
    assert_select "select[name=review_kind] option[value=approve]", count: 0
    assert_select "select[name=review_kind] option[value=comment]"
    File.write(Rails.root.join("tmp/screenshots/review_claim_held_by_other.html").tap { it.dirname.mkpath }, response.body)
  end

  test "another reviewer can take over the claim after confirming in a dialog" do
    get review_project_path(@project)

    sign_in_as @other
    get review_project_path(@project)
    assert_select "dialog#take-over-claim", text: /Elderbug is reviewing this/
    assert_select "dialog#take-over-claim form[action=?]", review_project_claim_path(@project)

    freeze_time do
      post review_project_claim_path(@project), params: { from: @reviewer.id }

      assert_redirected_to review_project_path(@project)
      @project.reload
      assert_equal @other, @project.claimed_by
      assert_equal 30.minutes.from_now, @project.claimed_until
    end

    follow_redirect!
    assert_select "select[name=review_kind] option[value=approve]"
    File.write(Rails.root.join("tmp/screenshots/review_claim_taken_over.html").tap { it.dirname.mkpath }, response.body)

    sign_in_as @reviewer
    post review_project_decision_path(@project),
         params: { review_decision: { verdict: "reject", message: "The demo link is dead." } }
    assert_response :unprocessable_content
    assert @project.reload.submitted?
  end

  test "taking over fails if the claim changed hands since the page loaded" do
    third = create_reviewer(name: "Sly")
    get review_project_path(@project)

    sign_in_as @other
    post review_project_claim_path(@project), params: { from: third.id }

    assert_redirected_to review_project_path(@project)
    assert_equal @reviewer, @project.reload.claimed_by
  end

  test "a flagged submission can't be taken over by a reviewer" do
    get review_project_path(@project)
    @project.update_columns(flagged_at: Time.current)

    sign_in_as @other
    post review_project_claim_path(@project), params: { from: @reviewer.id }

    assert_equal @reviewer, @project.reload.claimed_by
  end

  test "a reviewer can't take over the claim on their own submission" do
    own = create_shipped_project(user: @other)
    get review_project_path(own)

    sign_in_as @other
    get review_project_path(own)
    assert_select "dialog#take-over-claim", count: 0

    post review_project_claim_path(own), params: { from: @reviewer.id }

    assert_equal @reviewer, own.reload.claimed_by
  end

  test "a reviewer opening their own submission doesn't claim it" do
    own = create_shipped_project(user: @other)
    sign_in_as @other
    get review_project_path(own)

    assert_nil own.reload.claimed_by
  end

  test "a second reviewer can't decide a submission someone else holds" do
    get review_project_path(@project)

    sign_in_as @other
    post review_project_decision_path(@project),
         params: { review_decision: { verdict: "reject", message: "The demo link is dead." } }

    assert_response :unprocessable_content
    assert @project.reload.submitted?
    assert_match(/Elderbug is reviewing this for 30 more minutes\./, response.body)
  end

  test "a decision from a form left open past the claim is refused once someone else holds it" do
    get review_project_path(@project)

    travel 31.minutes do
      sign_in_as @other
      get review_project_path(@project)

      sign_in_as @reviewer
      post review_project_decision_path(@project),
           params: { review_decision: { verdict: "reject", message: "The demo link is dead." } }

      assert @project.reload.submitted?
      assert_equal @other, @project.claimed_by
    end
  end

  test "flagging a submission frees the claim for an admin" do
    get review_project_path(@project)

    post review_project_flag_path(@project), params: { project_event: { body: "Looks copied." } }

    assert @project.reload.flagged?
    assert_nil @project.claimed_by
  end

  test "an expired claim goes to whoever opens it next" do
    get review_project_path(@project)

    travel 31.minutes do
      sign_in_as @other
      get review_project_path(@project)

      assert_equal @other, @project.reload.claimed_by
    end
  end

  test "release frees the claim and returns to the queue" do
    get review_project_path(@project)

    delete review_project_claim_path(@project)

    assert_redirected_to review_root_path
    assert_nil @project.reload.claimed_by
  end

  test "release leaves someone else's claim alone" do
    get review_project_path(@project)

    sign_in_as @other
    delete review_project_claim_path(@project)

    assert_equal @reviewer, @project.reload.claimed_by
  end

  test "skip opens the next unclaimed one, wraps round to the start, and hides nothing" do
    third = create_shipped_project
    sign_in_as @other
    get review_project_path(@next)
    sign_in_as @reviewer
    get review_project_path(@project)

    post review_project_skip_path(@project)

    assert_redirected_to review_project_path(third)
    assert_nil @project.reload.claimed_by

    post review_project_skip_path(third)
    assert_redirected_to review_project_path(@project)

    get review_root_path
    assert_select "a[href=?]", review_project_path(@project)
    assert_select "a[href=?]", review_project_path(third)
    File.write(Rails.root.join("tmp/review_queue_after_skips.html"), response.body)
  end

  test "deciding a submission ends the claim" do
    get review_project_path(@project)

    post review_project_decision_path(@project),
         params: { review_decision: { verdict: "reject", message: "The demo link is dead." } }

    assert @project.reload.rejected?
    assert_nil @project.claimed_by
  end
end
