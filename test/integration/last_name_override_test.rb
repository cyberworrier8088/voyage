# frozen_string_literal: true

require "test_helper"

class LastNameOverrideTest < ActionDispatch::IntegrationTest
  NOTE = "They contacted staff because they do not have a last name in their documents."

  setup do
    @member = create_user(first_name: "Ada", last_name: "L", slack_id: "U9")
    @admin = create_user(role: :super_admin)
  end

  def additional_justification(user)
    project = create_shipped_project(user: user, hackatime_names: %w[alpha])
    record_ship_hours(project, seconds: 12 * 3600)
    reviewer = create_reviewer(slack_id: "UR1")
    project.approve!(reviewer: reviewer, message: "Nice work.", justification: "Checked.",
                     hours: project.next_hour_review(reviewer: reviewer))
    review = project.reload.hour_reviews.newest_first.first
    Airtable::YswsRow.for(review)[Airtable::YswsRow::ADDITIONAL_FIELD]
  end

  test "an admin override lets a one-letter last name ship and notes it in the justification" do
    assert_not @member.can_ship?

    sign_in_as @admin
    get edit_admin_user_path(@member)
    assert_select "input[type=checkbox][name='user[last_name_override]']"

    patch admin_user_path(@member), params: { user: { last_name_override: "1" } }

    assert @member.reload.last_name_override?
    assert @member.can_ship?
    assert_equal({ "from" => "false", "to" => "true" },
                 AdminAction.where(target: @member).newest_first.first.details["last_name_override"])

    get admin_user_path(@member)
    assert_select "[data-testid=standing-chips]", text: /last name/i
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/last_name_override_admin.html"), response.body)

    sign_in_as @member
    get projects_path
    assert_select ".verify-banner", count: 0

    post ship_project_path(create_project(user: @member))
    assert_no_match(/last name/i, flash[:alert].to_s)

    assert_includes additional_justification(@member), NOTE
  end

  test "the justification has no note without the override" do
    assert_not_includes additional_justification(create_user(first_name: "Ada", last_name: "Lovelace")), NOTE
  end

  test "an admin can't set the override on their own account" do
    admin = create_user(admin: true, last_name: "L")
    sign_in_as admin

    patch admin_user_path(admin), params: { user: { last_name_override: "1" } }

    assert_not admin.reload.last_name_override?
  end
end
