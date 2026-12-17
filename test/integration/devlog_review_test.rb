# frozen_string_literal: true

require "test_helper"

class DevlogReviewTest < ActionDispatch::IntegrationTest
  setup do
    @project = create_shipped_project(hackatime_names: %w[thing])
    record_ship_hours(@project, seconds: 3600)
    @devlog = create_devlog(@project)
    @reviewer = create_reviewer
    sign_in_as(@reviewer)
  end

  def decide(verdict: "approve", **attrs)
    post review_project_decision_path(@project), params: {
      review_decision: { verdict: verdict, message: "Read it.", justification: "It is real.",
                         technical_features: "A game loop.", **attrs }
    }
  end

  test "counting a devlog pays nothing until the submission is approved" do
    assert_no_difference "LedgerEntry.where(kind: :devlogged).count" do
      patch review_project_devlog_path(@project, @devlog),
            params: { verdict: "approve", devlog: { review_note: "Real work." } }
    end

    assert_redirected_to review_project_path(@project, anchor: @devlog.event.anchor)
    assert @devlog.reload.approved?
    assert_equal @reviewer, @devlog.reviewer
    assert_equal "Real work.", @devlog.review_note

    assert_difference "LedgerEntry.where(kind: :devlogged).count", 1 do
      decide
    end

    assert @project.reload.approved?
  end

  test "a devlog goes back only with a reason" do
    patch review_project_devlog_path(@project, @devlog), params: { verdict: "reject" }

    assert_equal "A reason is required for a devlog rejection.", flash[:alert]
    assert @devlog.reload.pending?

    patch review_project_devlog_path(@project, @devlog),
          params: { verdict: "reject", devlog: { review_note: "This is the submission, not a devlog." } }

    assert @devlog.reload.rejected?
  end

  test "a submission cannot be decided while one of its devlogs is unanswered" do
    decide

    assert_response :unprocessable_content
    assert_select "body", text: /1 devlog written since the last ship is still waiting/
    assert @project.reload.submitted?

    patch review_project_devlog_path(@project, @devlog), params: { verdict: "approve" }
    decide

    assert @project.reload.approved?
  end

  test "an earlier round's devlogs do not hold up this one" do
    @devlog.approve!(reviewer: @reviewer)
    @project.reject!(reviewer: @reviewer, reason: "Send it back once more.")
    stale = create_devlog(@project)
    @project.reload.ship!(actor: @project.user)
    record_ship_hours(@project, seconds: 3600)

    assert_equal [ stale ], @project.devlogs_awaiting_review.to_a

    patch review_project_devlog_path(@project, stale), params: { verdict: "approve" }
    decide

    assert @project.reload.approved?
    assert_equal 2, LedgerEntry.where(kind: :devlogged).count
  end

  test "a devlog written after a rejection waits for the reship" do
    @devlog.approve!(reviewer: @reviewer)
    @project.reject!(reviewer: @reviewer, reason: "Send it back once more.")
    waiting = create_devlog(@project)

    get review_project_path(@project)
    assert_select "##{waiting.event.anchor} .devlog-answer", count: 0

    patch review_project_devlog_path(@project, waiting), params: { verdict: "approve" }
    assert_match(/waits until the project is shipped again/, flash[:alert])
    assert waiting.reload.pending?

    @project.reload.ship!(actor: @project.user)
    get review_project_path(@project)
    assert_select "##{waiting.event.anchor} .devlog-answer"

    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/devlog_waits_for_reship.html"), response.body)
  end

  test "a reviewer cannot answer a devlog on their own submission" do
    mine = create_shipped_project(user: @reviewer, hackatime_names: %w[mine])
    devlog = create_devlog(mine)

    patch review_project_devlog_path(mine, devlog), params: { verdict: "approve" }

    assert_equal "You can't review your own devlog.", flash[:alert]
    assert devlog.reload.pending?
  end

  test "a super admin can answer a devlog on their own submission" do
    boss = create_user(role: :super_admin)
    sign_in_as boss
    mine = create_shipped_project(user: boss, hackatime_names: %w[mine])
    devlog = create_devlog(mine)

    patch review_project_devlog_path(mine, devlog), params: { verdict: "approve" }

    assert devlog.reload.approved?
    assert_equal boss, devlog.reviewer
  end

  test "a devlog cannot be answered twice" do
    patch review_project_devlog_path(@project, @devlog), params: { verdict: "approve" }
    patch review_project_devlog_path(@project, @devlog),
          params: { verdict: "reject", devlog: { review_note: "Changed my mind." } }

    assert_equal "That devlog has already been reviewed.", flash[:alert]
    assert @devlog.reload.approved?
  end

  test "a rejection keeps every answer already written on the devlogs" do
    patch review_project_devlog_path(@project, @devlog),
          params: { verdict: "approve", devlog: { review_note: "Real work." } }

    post review_project_decision_path(@project),
         params: { review_decision: { verdict: "reject", message: "Not this round." } }

    assert @project.reload.rejected?
    @devlog.reload

    assert @devlog.approved?
    assert_equal "Real work.", @devlog.review_note
    assert_equal @reviewer, @devlog.reviewer

    sign_in_as(@project.user)
    get project_path(@project)

    assert_select "body", text: /by #{@reviewer.display_name}/
  end

  test "the last answer can be undone and answered again" do
    patch review_project_devlog_path(@project, @devlog),
          params: { verdict: "approve", devlog: { review_note: "Real work." } }
    assert @devlog.reload.approved?

    get review_project_path(@project)
    assert_select "form[action=?]", undo_review_project_devlog_path(@project, @devlog)

    delete undo_review_project_devlog_path(@project, @devlog)

    assert_redirected_to review_project_path(@project, anchor: @devlog.event.anchor)
    @devlog.reload
    assert @devlog.pending?
    assert_nil @devlog.reviewer
    assert_nil @devlog.review_note
  end

  test "a Turbo request answers a devlog without a redirect" do
    turbo = { "Accept" => "text/vnd.turbo-stream.html" }
    second = create_devlog(@project)

    patch review_project_devlog_path(@project, @devlog), params: { verdict: "reject" }, headers: turbo
    assert_response :unprocessable_entity
    assert_match "A reason is required for a devlog rejection.", response.body
    assert_select "turbo-stream[target=?]", @devlog.event.anchor, count: 0
    assert @devlog.reload.pending?

    patch review_project_devlog_path(@project, @devlog), params: { verdict: "approve" }, headers: turbo
    assert_response :success
    assert @devlog.reload.approved?
    assert_select "turbo-stream[action=replace][target=?]", @devlog.event.anchor
    assert_select "turbo-stream[target=?]", second.event.anchor, count: 0
    assert_select("turbo-stream[action=update][target=?] template", "timeline-pending-devlogs") { assert_select "a", text: /1 devlog waiting/ }
    assert_select("turbo-stream[action=update][target=?] template", "review-devlog-wait") { assert_select "p", text: /1 update waiting/ }
    assert_select "turbo-stream[action=replace][target=?] template", "review-devlog-coins" do
      assert_select "#review-devlog-coins", text: @project.unpaid_devlog_coins.to_s
    end
    assert_match undo_review_project_devlog_path(@project, @devlog), response.body

    patch review_project_devlog_path(@project, second), params: { verdict: "approve" }, headers: turbo
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/review_devlog_turbo_stream.html"), response.body)
    assert_select "turbo-stream[action=replace][target=?]", @devlog.event.anchor
    assert_select "turbo-stream[action=replace][target=?]", second.event.anchor
    assert_no_match undo_review_project_devlog_path(@project, @devlog), response.body
    assert_match undo_review_project_devlog_path(@project, second), response.body
    assert_select("turbo-stream[action=update][target=?] template", "review-devlog-wait") { assert_select "p", count: 0 }

    delete undo_review_project_devlog_path(@project, second), headers: turbo
    assert_response :success
    assert second.reload.pending?
    assert_match review_project_devlog_path(@project, second), response.body
    assert_match undo_review_project_devlog_path(@project, @devlog), response.body
  end

  test "only the last answer can be undone" do
    second = create_devlog(@project)
    [ @devlog, second ].each do |devlog|
      patch review_project_devlog_path(@project, devlog),
            params: { verdict: "approve", devlog: { review_note: "Real work." } }
    end

    delete undo_review_project_devlog_path(@project, @devlog)

    assert_equal "This devlog comment can no longer be undone.", flash[:alert]
    assert @devlog.reload.approved?
    get review_project_path(@project)
    assert_select "form[action=?]", undo_review_project_devlog_path(@project, @devlog), count: 0
    assert_select "form[action=?]", undo_review_project_devlog_path(@project, second)
  end

  test "an answer cannot be undone once the submission has been decided" do
    patch review_project_devlog_path(@project, @devlog),
          params: { verdict: "approve", devlog: { review_note: "Real work." } }
    decide
    assert @project.reload.approved?

    delete undo_review_project_devlog_path(@project, @devlog)

    assert_equal "This devlog comment can no longer be undone.", flash[:alert]
    assert @devlog.reload.approved?
  end

  test "the panel loads its devlogs in one query however many there are" do
    get review_project_path(@project)
    one = count_queries { get review_project_path(@project) }

    4.times { create_devlog(@project) }
    five = count_queries { get review_project_path(@project) }

    assert_operator five - one, :<=, 2,
                    "four more devlogs cost #{five - one} more queries"
  end

  def count_queries(&block)
    count = 0
    counter = ->(*, payload) { count += 1 unless payload[:name].in?(%w[SCHEMA TRANSACTION]) }
    ActiveSupport::Notifications.subscribed(counter, "sql.active_record", &block)
    count
  end
end
