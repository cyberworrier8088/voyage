# frozen_string_literal: true

require "test_helper"

# A rejected or reverted project can be deleted by its owner while payouts, rounds, returns and follows still point at it.
class DeletedProjectReferencesTest < ActionDispatch::IntegrationTest
  setup do
    @was_rate = ReviewPayout.spot_check_rate
    ReviewPayout.spot_check_rate = 0
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    @reviewer = create_reviewer
    @admin = create_user(admin: true)
    @project = create_shipped_project(user: create_user(username: "quirrel"), title: "Pantheon Timer")
  end

  teardown { ReviewPayout.spot_check_rate = @was_rate }

  def approve_and_export
    @project.approve!(reviewer: @reviewer, message: "Good.", justification: nil,
                      hours: @project.next_hour_review(reviewer: @reviewer))
    @project.reload.hour_reviews.sole.tap { it.update!(airtable_record_id: "recExp", exported_at: Time.current) }
  end

  def revert_and_delete(review)
    @project.revert!(actor: @admin, reason: "The repo is empty.", round_id: review.id)
    assert @project.reload.delete_by!(actor: @project.user)
  end

  def save_page(name) = File.write(Rails.root.join("tmp/screenshots/#{name}.html"), response.body)

  test "the earnings page names a deleted project without linking to it" do
    @project.reject!(reviewer: @reviewer, reason: "The demo link is dead.")
    ReviewPayout.find_by!(reviewer: @reviewer, project: @project).update!(spot_check: :pending)
    assert @project.reload.delete_by!(actor: @project.user)

    [ @reviewer, @admin ].each do |user|
      sign_in_as(user)
      get review_earnings_path

      assert_response :success
      assert_match "Pantheon Timer", response.body
      assert_no_match review_project_path(@project), response.body
    end
    save_page("earnings_deleted_project")
  end

  test "unified reviews list a round on a deleted project only with the deleted filter off" do
    review = approve_and_export
    revert_and_delete(review)

    sign_in_as(@admin)
    get review_unified_reviews_path(tab: "reverted")
    assert_response :success
    assert_no_match "Pantheon Timer", response.body
    assert_select "a[href=?]", review_unified_reviews_path(tab: "reverted", deleted: 1), text: "Show deleted"

    %w[list gallery].each do |view|
      get review_unified_reviews_path(tab: "reverted", deleted: 1, view: view)
      assert_response :success
      assert_match "Pantheon Timer", response.body
      assert_select "a[href=?]", review_unified_review_path(review), count: 0
      assert_select "a[href=?]", review_unified_reviews_path(tab: "reverted"), text: "Hide deleted"
      save_page("unified_reviews_deleted_project_#{view}")
    end
    get review_unified_reviews_path(tab: "not_exported", deleted: 1)
    assert_response :success

    get review_unified_review_path(review)
    assert_response :not_found
    post message_review_unified_review_path(review), params: { recipient: "reviewer", text: "Hi." }
    assert_response :not_found
  end

  test "an open return on a deleted project is listed only with the deleted filter off and can't be answered" do
    review = approve_and_export
    review_return = ReviewReturn.create!(hour_review: review, requested_by: @admin, reason: "Say what the demo showed.")
    revert_and_delete(review)

    sign_in_as(@reviewer)
    get review_root_path
    assert_response :success
    assert_no_match "Say what the demo showed.", response.body
    assert_select "a[href=?]", review_root_path(deleted: 1), text: "Show 1 deleted"

    get review_root_path(deleted: 1)
    assert_response :success
    assert_match "Say what the demo showed.", response.body
    assert_select "a[href=?]", review_project_path(@project), count: 0
    assert_select "a[href=?]", review_root_path, text: "Hide deleted"
    save_page("review_queue_return_deleted_project")

    patch review_return_path(review_return), params: { review_return: { technical_features: "The demo ran a full timer." } }
    assert_response :not_found
    assert_not review_return.reload.resolved?
  end

  test "unfollowing a deleted project removes the follow" do
    member = create_user
    member.follow!(@project)
    follow = member.follows.sole
    @project.reject!(reviewer: @reviewer, reason: "The demo link is dead.")
    assert @project.reload.delete_by!(actor: @project.user)

    sign_in_as(member)
    delete follow_path(follow), headers: { "Accept" => "text/vnd.turbo-stream.html" }

    assert_response :redirect
    assert_not Follow.exists?(follow.id)
  end
end
