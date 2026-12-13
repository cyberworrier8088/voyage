# frozen_string_literal: true

require "test_helper"

class ReshipHandbackTest < ActionDispatch::IntegrationTest
  setup do
    @project = create_shipped_project(repo_url: "https://example.com/repo")
    @rejecter = create_reviewer
    @project.reject!(reviewer: @rejecter, reason: "The demo link is broken.")
    @other = create_reviewer
  end

  def reship! = assert(@project.reload.ship!(actor: @project.user))

  test "a reship goes back to the reviewer who rejected it for a day" do
    reship!

    assert_equal @rejecter.id, @project.reload.claimed_by_id
    assert_in_delta Project::RESHIP_HOLD.from_now, @project.claimed_until, 5.seconds
    assert_includes @project.assigned_reviewers, @rejecter
    assert_not @project.claim!(@other)

    sign_in_as(@rejecter)
    get review_root_path
    assert_select "a[href^='#{review_project_path(@project)}']"
    get review_project_path(@project)
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/reship_handback_review.html"), response.body)

    assert_operator @project.reload.claimed_until, :>, 23.hours.from_now, "opening it doesn't shorten the hold"

    sign_in_as(@other)
    get review_project_path(@project)
    assert_match "#{@rejecter.display_name} is reviewing this for 24 more hours", response.body
  end

  test "a reship another reviewer took over leaves the rejecter's Yours section for the queue" do
    reship!
    sign_in_as(@other)
    post review_project_claim_path(@project), params: { from: @rejecter.id }
    assert_equal @other.id, @project.reload.claimed_by_id

    sign_in_as(@rejecter)
    get review_root_path(view: "list")

    assert_select "[data-section=mine] a[href^='#{review_project_path(@project)}']", count: 0
    assert_select "[data-section=queue] a[href^='#{review_project_path(@project)}']"
  end

  test "after a day the reship opens to the queue" do
    reship!

    travel Project::RESHIP_HOLD + 1.minute do
      assert @project.reload.claim!(@other)
    end
  end

  test "a rejecter who can no longer review isn't held for" do
    @rejecter.update!(role: :participant)
    reship!

    assert_nil @project.reload.claimed_by_id
  end

  test "a first ship isn't held for anyone" do
    project = create_shipped_project(repo_url: "https://example.com/other")

    assert_nil project.claimed_by_id
  end
end
