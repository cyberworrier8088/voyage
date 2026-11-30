# frozen_string_literal: true

require "test_helper"

class ReviewMyDecisionsTest < ActionDispatch::IntegrationTest
  test "a reviewer narrows the rejected list to the projects they rejected" do
    me = create_reviewer(name: "Cloth")
    other = create_reviewer(name: "Tiso")
    mine = create_shipped_project(title: "Mine Rejected")
    theirs = create_shipped_project(title: "Their Rejected")
    mine.reject!(reviewer: me, reason: "Dead demo.")
    theirs.reject!(reviewer: other, reason: "No README.")
    sign_in_as me

    get review_root_path(list: "rejected")
    assert_includes response.body, "Their Rejected"
    assert_select "a[href=?]", review_root_path(list: "rejected", mine: "1"), text: "Only mine"

    get review_root_path(list: "rejected", mine: "1")
    assert_includes response.body, "Mine Rejected"
    assert_not_includes response.body, "Their Rejected"
    assert_select ".stat-filter.is-current strong", text: "1"
    File.write(Rails.root.join("tmp/screenshots/review_my_decisions.html"), response.body)
  end
end
