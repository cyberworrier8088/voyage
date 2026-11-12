# frozen_string_literal: true

require "test_helper"

class ReviewStaffNotificationsTest < ActionDispatch::IntegrationTest
  setup do
    @project = create_shipped_project(title: "Mantis Claw")
    @reviewer = create_reviewer(name: "Cloth")
    @admin = create_user(admin: true, name: "Elderbug")
  end

  test "a newly tagged reviewer hears about it, an already tagged one doesn't hear again" do
    other = create_reviewer(name: "Tiso")
    sign_in_as @reviewer

    patch review_project_assignment_path(@project), params: { assignment: { reviewer_ids: [ other.id ] } }
    patch review_project_assignment_path(@project), params: { assignment: { reviewer_ids: [ other.id, @admin.id ] } }

    note = other.notifications.sole
    assert_equal "Cloth tagged you on Mantis Claw", note.title
    assert_equal review_project_path(@project), note.path
    assert_equal 1, @admin.notifications.where(kind: :review).count
  end

  test "admins hear about a flag, and the flagger hears when it's cleared" do
    second_admin = create_user(admin: true, name: "Myla")
    sign_in_as @reviewer
    post review_project_flag_path(@project), params: { project_event: { body: "Hours look padded." } }

    [ @admin, second_admin ].each do |admin|
      note = admin.notifications.sole
      assert_equal "Cloth flagged Mantis Claw for an admin", note.title
      assert_equal "Hours look padded.", note.body
    end
    assert_empty @project.user.notifications.where(kind: :review)

    sign_in_as @admin
    delete review_project_flag_path(@project), params: { project_event: { body: "Hours check out." } }
    note = @reviewer.notifications.sole
    assert_equal "Elderbug cleared your flag on Mantis Claw", note.title
    assert_equal "Hours check out.", note.body

    sign_in_as @reviewer
    get notifications_path
    assert_select "body", text: /Elderbug cleared your flag on Mantis Claw/
    File.write(Rails.root.join("tmp/screenshots/review_staff_notifications.html"), response.body)
  end

  test "the reviewer who rejected a project hears when it's shipped again" do
    sign_in_as @reviewer
    post review_project_decision_path(@project), params: {
      review_decision: { verdict: "reject", message: "The demo link is dead." }
    }
    assert @project.reload.rejected?

    assert @project.ship!(actor: @project.user, summary: "Fixed the demo link.")
    note = @reviewer.notifications.where(kind: :review).sole
    assert_equal "Mantis Claw was shipped again after you rejected it", note.title
    assert_equal review_project_path(@project), note.path

    get notifications_path
    assert_select "body", text: /shipped again after you rejected it/
    File.write(Rails.root.join("tmp/screenshots/review_reship_notification.html"), response.body)
  end
end
