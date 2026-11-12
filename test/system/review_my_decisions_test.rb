# frozen_string_literal: true

require "application_system_test_case"

class ReviewMyDecisionsSystemTest < ApplicationSystemTestCase
  test "a reviewer switches the rejected list to only their own decisions" do
    me = create_reviewer(name: "Cloth")
    create_shipped_project(title: "Mine Rejected").reject!(reviewer: me, reason: "Dead demo.")
    create_shipped_project(title: "Their Rejected").reject!(reviewer: create_reviewer(name: "Tiso"), reason: "No README.")
    sign_in_as me

    visit review_root_path(list: "rejected")
    click_on "Only mine"
    assert_text "Mine Rejected"
    assert_no_text "Their Rejected"
    assert_link "Everyone's"
    screenshot "review_my_decisions"
  end
end
