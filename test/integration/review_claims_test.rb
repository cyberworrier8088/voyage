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
    end
  end

  test "another reviewer sees the claim and does not take it over" do
    get review_project_path(@project)

    sign_in_as @other
    get review_project_path(@project)

    assert_equal @reviewer, @project.reload.claimed_by
    assert_select ".review-decision", text: /Elderbug is reviewing this/
    assert_select "form#review_decision_form"
  end

  test "an expired claim goes to whoever opens it next" do
    get review_project_path(@project)

    travel 31.minutes do
      sign_in_as @other
      get review_project_path(@project)

      assert_equal @other, @project.reload.claimed_by
    end
  end

  test "the queue names who holds a claim" do
    get review_project_path(@project)

    sign_in_as @other
    get review_root_path

    assert_select "td", text: /Elderbug is reviewing/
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

  test "skip hides the submission from that reviewer for three hours and opens the next unclaimed one" do
    third = create_shipped_project
    sign_in_as @other
    get review_project_path(@next)
    sign_in_as @reviewer
    get review_project_path(@project)

    post review_project_skip_path(@project)

    assert_redirected_to review_project_path(third)
    assert_nil @project.reload.claimed_by

    get review_root_path
    assert_select "a[href=?]", review_project_path(@project), count: 0

    travel 3.hours + 1.minute do
      get review_root_path
      assert_select "a[href=?]", review_project_path(@project)
    end
  end

  test "skip with nothing left goes back to the queue" do
    post review_project_skip_path(@next)
    post review_project_skip_path(@project)

    assert_redirected_to review_root_path
    assert_equal "Nothing else is waiting.", flash[:notice]
  end

  test "deciding a submission ends the claim" do
    get review_project_path(@project)

    post review_project_decision_path(@project),
         params: { review_decision: { verdict: "reject", message: "The demo link is dead." } }

    assert @project.reload.rejected?
    assert_nil @project.claimed_by
  end

  test "the more menu offers release and skip" do
    get review_project_path(@project)

    assert_select "details.review-more button", text: "Release"
    assert_select "details.review-more button", text: "Skip and get next"

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/review_claims.html"), response.body)
  end
end
