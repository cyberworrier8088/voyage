# frozen_string_literal: true

require "test_helper"

class ShipMomentTest < ActionDispatch::IntegrationTest
  def approve_with_hours(project)
    reviewer = create_reviewer
    record_ship_hours(project, seconds: 4 * 3600)
    project.approve!(reviewer: reviewer, message: "Good.", justification: nil,
                     hours: project.next_hour_review(reviewer: reviewer))
    project.reload
  end

  test "the coins land on the first visit and not on the ones after it" do
    project = approve_with_hours(create_shipped_project)
    sign_in_as(project.user)

    get project_path(project)

    assert_select ".outcome .tally", message: "the coins are on the arrival"
    assert_select ".outcome__skip"

    get project_path(project)

    assert_select ".outcome .tally", count: 0, message: "the coins are spent news"
    assert_select ".outcome__skip", count: 0, message: "and there is nothing left to skip"
  end

  test "the verdict headline is on the arrival and not after it" do
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: "The demo link opens a 404.")
    sign_in_as(project.user)

    get project_path(project)

    assert_select ".outcome h2", text: "Rejected."

    get project_path(project)

    assert_select ".outcome h2", count: 0, message: "the headline goes"
    assert_select "body", text: /The demo link opens a 404\./,
                  message: "the reviewer's own words stay"
  end

  test "a later act celebrates on its own arrival" do
    project = create_shipped_project
    sign_in_as(project.user)
    get project_path(project)
    get project_path(project)

    approve_with_hours(project)
    get project_path(project)

    assert_select ".outcome .tally", message: "the approval is its own arrival"
  end

  test "the outcome is in a live region as one sentence" do
    project = approve_with_hours(create_shipped_project)
    sign_in_as(project.user)

    get project_path(project)

    assert_select "[role=status]", text: /Approved\..*#{ShopItem.coins_for_hours(4)} coins/m
  end

  test "a draft gets no outcome, because nobody has seen it" do
    project = create_project
    sign_in_as(project.user)

    get project_path(project)

    assert_select ".outcome", count: 0
  end
end
