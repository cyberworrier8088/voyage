# frozen_string_literal: true

require "test_helper"

class ReshipApprovedProjectTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  SHIP_TAGS = { project_type: "software", platforms: %w[web] }.freeze

  setup do
    @project = create_shipped_project(hackatime_names: %w[alpha])
    @reviewer = create_reviewer
    record_ship_hours(@project, seconds: 10 * 3600)
    sign_in_as @reviewer
    approve
    assert @project.reload.approved?
  end

  def approve
    post review_project_decision_path(@project), params: {
      review_decision: { verdict: "approve", message: "Approved.", justification: "Commits check out.",
                         technical_features: "A parser." }
    }
  end

  def reship(note: "Added multiplayer.")
    sign_in_as @project.user
    post ship_project_path(@project), params: { project: SHIP_TAGS.merge(reship_summary: note) }
    @project.reload
  end

  test "an approved project can be reshipped, reviewed for its new hours and exported again" do
    sign_in_as @project.user
    get project_path(@project)
    assert_select "a.project-ship", text: /Reship/

    reship
    assert @project.submitted?
    assert_equal "Added multiplayer.", @project.reship_note
    assert LedgerEntry.exists?(user: @project.user, kind: :reshipped, source: @project)

    record_ship_hours(@project, seconds: 4 * 3600)
    sign_in_as @reviewer
    assert_enqueued_with job: YswsExportJob do
      approve
    end

    @project.reload
    assert @project.approved?
    assert @project.reward_released?
    assert_equal [ 10.0, 4.0 ], @project.hour_reviews.order(:created_at).map(&:approved_hours)
    assert_equal 1, LedgerEntry.where(user: @project.user, kind: :approved, source: @project).count

    sign_in_as @project.user
    get project_path(@project)
    File.write(Rails.root.join("tmp/screenshots/reshipped-approved-project.html").tap { |p| p.dirname.mkpath },
               response.body)
  end

  test "a rejected reship keeps the earlier approval's hours and coins and cannot be deleted" do
    reship
    sign_in_as @reviewer
    post review_project_decision_path(@project), params: {
      review_decision: { verdict: "reject", message: "The new lobby crashes on join." }
    }

    @project.reload
    assert @project.rejected?
    assert_equal 10.0, @project.approved_hours
    assert LedgerEntry.paid?(user: @project.user, kind: :approved, source: @project)

    sign_in_as @project.user
    get edit_project_path(@project)
    assert_select "#withdraw_project", count: 0
    delete project_path(@project)
    assert_not @project.reload.deleted?
    assert_not @project.delete_by!(actor: create_user(admin: true))
  end

  test "devlogs written after approval wait for the reship and are paid on its approval" do
    devlog = create_devlog(@project)
    assert devlog.persisted?

    reship
    assert_includes @project.devlogs_awaiting_review, devlog

    sign_in_as @reviewer
    devlog.approve!(reviewer: @reviewer)
    assert_not devlog.reload.paid?

    record_ship_hours(@project, seconds: 4 * 3600)
    approve
    assert devlog.reload.paid?
  end
end
