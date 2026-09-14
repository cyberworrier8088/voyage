# frozen_string_literal: true

require "test_helper"

class ShipMomentTest < ActionDispatch::IntegrationTest
  test "every beat is in the HTML before anything runs" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_response :success
    assert_select ".outcome"
    assert_select ".outcome__step", minimum: 3
    assert_select "body", text: /Shipped\./
    assert_select "body", text: /coins/
    assert_select "body", text: /First Light/, message: "the badge it earned is on the page"
  end

  test "the coins land on the first visit and not on the ones after it" do
    project = create_shipped_project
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

  test "a second visit carries no card at all" do
    project = create_shipped_project
    sign_in_as(project.user)
    get project_path(project)

    get project_path(project)

    assert_select ".outcome", count: 0
  end

  test "a later act celebrates on its own arrival" do
    project = create_shipped_project
    sign_in_as(project.user)
    get project_path(project)
    get project_path(project)

    project.approve!(reviewer: create_reviewer, message: "Good.", justification: nil)
    get project_path(project)

    assert_select ".outcome .tally", message: "the approval is its own arrival"
  end

  test "the outcome is in a live region as one sentence" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_select "[role=status]", text: /Shipped\..*coins/m
  end

  test "the sequence is skippable and says so" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_select "[data-action=?]", "outcome#skip"
  end

  test "it is a panel on the page and not a dialog" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_select "dialog", count: 0
    assert_select "[aria-modal]", count: 0
  end

  test "a draft gets no outcome, because nobody has seen it" do
    project = create_project
    sign_in_as(project.user)

    get project_path(project)

    assert_select ".outcome", count: 0
  end

  test "nothing else on the page fires a moment of its own" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_select ".outcome"
    assert_select "[data-controller~=impact]", count: 0
  end

  test "a rejection shows the reason and the way back" do
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: "The demo link 404s.")
    sign_in_as(project.user)

    get project_path(project)

    assert_response :success
    assert_select "body", text: /Rejected\./
    assert_select "body", text: /The demo link 404s\./
    assert_select "a[href=?]", edit_project_path(project)
  end

  test "a rejection is not dressed as an error" do
    project = create_shipped_project
    project.reject!(reviewer: create_reviewer, reason: "Nearly there.")
    sign_in_as(project.user)

    get project_path(project)

    assert_select ".outcome.plate--warning", count: 0
    assert_no_match(/\b(failed|invalid|error|rejected by)\b/i, response.body)
  end

  test "no state of a submission draws a next act card" do
    user = create_user
    waiting = create_shipped_project(user: user)
    approved = create_shipped_project(user: user)
    approved.approve!(reviewer: create_reviewer, message: "Good.", justification: nil)
    sign_in_as(user)

    [ waiting, approved.reload ].each do |project|
      get project_path(project)

      assert_select "body", text: /What to do next/, count: 0,
                    message: "#{project.status} still instructs"
    end
  end

  test "with nothing decided yet it quotes no wait at all" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_no_match(/have been decided about/, response.body)
  end

  test "nothing on the page predicts the verdict" do
    project = create_shipped_project
    sign_in_as(project.user)

    get project_path(project)

    assert_no_match(/you will be approved|once approved|when it is approved/i, response.body)
  end
end
