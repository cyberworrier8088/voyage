# frozen_string_literal: true

require "test_helper"

class ReviewBulkTagTest < ActionDispatch::IntegrationTest
  test "a reviewer tags someone on several queued submissions at once, keeping existing tags" do
    me = create_reviewer(name: "Cloth")
    hornet = create_reviewer(name: "Hornet")
    tiso = create_reviewer(name: "Tiso")
    first = create_shipped_project(title: "First Lamp")
    second = create_shipped_project(title: "Second Lamp")
    already = create_shipped_project(title: "Third Lamp")
    second.retag!(actor: me, reviewers: [ tiso ])
    already.retag!(actor: me, reviewers: [ hornet ])
    sign_in_as me

    get review_root_path(list: "waiting", view: "list")
    assert_select "input[name='project_ids[]'][value=?]", first.id.to_s
    assert_select "[data-controller=bulk-select] input[data-bulk-select-target=all]"
    assert_select "select[name=reviewer_id] option", text: "Hornet"
    File.write(Rails.root.join("tmp/screenshots/review_bulk_tag.html"), response.body)

    post review_bulk_assignment_path, params: { reviewer_id: hornet.id, list: "waiting",
                                                project_ids: [ first.id, second.id, already.id ] }
    assert_redirected_to review_root_path(list: "waiting")
    assert_equal "Tagged Hornet on 2 submissions.", flash[:notice]

    assert_equal [ hornet ], first.reload.assigned_reviewers.to_a
    assert_equal [ hornet, tiso ].map(&:id).sort, second.reload.assigned_reviewers.map(&:id).sort
    bell = hornet.notifications.sole
    assert_equal "Cloth tagged you on 2 submissions", bell.title
  end

  test "no reviewer or no ticks is refused, and members can't bulk tag" do
    me = create_reviewer
    project = create_shipped_project
    sign_in_as me

    post review_bulk_assignment_path, params: { project_ids: [ project.id ] }
    assert_equal "Pick a reviewer.", flash[:alert]
    post review_bulk_assignment_path, params: { reviewer_id: me.id }
    assert_equal "Tick at least one submission.", flash[:alert]

    demoted = create_reviewer
    demoted.update!(role: :participant)
    post review_bulk_assignment_path, params: { reviewer_id: demoted.id, project_ids: [ project.id ] }
    assert_equal "Pick a reviewer.", flash[:alert]
    assert_empty demoted.notifications

    sign_in_as create_user
    post review_bulk_assignment_path, params: { reviewer_id: me.id, project_ids: [ project.id ] }
    assert_empty project.reload.assigned_reviewers
  end
end
