# frozen_string_literal: true

require "test_helper"

# The reviewer's half of devlogs: answering each one, the verdict that waits for
# those answers, and the tick that narrows a long history to what was built.
class DevlogReviewTest < ActionDispatch::IntegrationTest
  setup do
    @project = create_shipped_project(hackatime_names: %w[thing])
    @devlog = create_devlog(@project)
    @reviewer = create_reviewer
    sign_in_as(@reviewer)
  end

  def decide(verdict: "approve", **attrs)
    post review_project_decision_path(@project), params: {
      review_decision: { verdict: verdict, message: "Read it.", justification: "It is real.",
                         **attrs }
    }
  end

  test "a devlog says how much tracked time it covers" do
    project = create_shipped_project
    first = create_devlog(project)
    second = create_devlog(project)

    assert_equal first.seconds_at, first.covered_seconds
    assert_equal second.seconds_at - first.seconds_at, second.covered_seconds

    sign_in_as create_reviewer
    get review_project_path(project)

    assert_select "p", text: /Covers #{second.covered_hours}h tracked since their last devlog/
  end

  test "the panel counts what is waiting and offers both answers" do
    get review_project_path(@project)

    assert_response :success
    assert_select ".review-reviews", text: /1 devlog in this ship is waiting/
    assert_select ".devlog-answer button[value=approve]"
    assert_select ".devlog-answer button[value=reject]"
    # And the tick that hides the paperwork, on when the page arrives.
    assert_select "[data-controller=timeline-filter] input[checked][data-timeline-filter-target=toggle]"
    assert_select "label", text: /Hide non-ship events/
    assert_select "li[data-kind=devlogged]"
  end

  test "counting a devlog pays nothing until the submission is approved" do
    assert_no_difference "LedgerEntry.where(kind: :devlogged).count" do
      patch review_project_devlog_path(@project, @devlog),
            params: { verdict: "approve", devlog: { review_note: "Real work." } }
    end

    # Back to the devlog's own row, so a reviewer working down a round is not
    # thrown to the top of the page every time they answer one.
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

    assert_equal "A devlog goes back with a reason, so the writer knows what was wrong.", flash[:alert]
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

  # Sending it back is a verdict too, and it waits on the same answers.
  test "a rejection waits on the devlogs as well" do
    post review_project_decision_path(@project),
         params: { review_decision: { verdict: "reject", message: "Not yet." } }

    assert_response :unprocessable_content
    assert @project.reload.submitted?
  end

  test "an earlier round's devlogs do not hold up this one" do
    @devlog.approve!(reviewer: @reviewer)
    @project.reject!(reviewer: @reviewer, reason: "Send it back once more.")
    stale = create_devlog(@project)
    @project.reload.ship!(actor: @project.user)

    assert_equal [ stale ], @project.devlogs_this_round.to_a

    patch review_project_devlog_path(@project, stale), params: { verdict: "approve" }
    decide

    assert @project.reload.approved?
    # Both of them, paid at the one moment the submission was released.
    assert_equal 2, LedgerEntry.where(kind: :devlogged).count
  end

  test "a reviewer cannot answer a devlog on their own submission" do
    mine = create_shipped_project(user: @reviewer, hackatime_names: %w[mine])
    devlog = create_devlog(mine)

    patch review_project_devlog_path(mine, devlog), params: { verdict: "approve" }

    assert_equal "You cannot review your own devlog.", flash[:alert]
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

    assert_equal "That devlog has already been answered.", flash[:alert]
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

  test "counting a devlog says nothing to the writer" do
    assert_no_enqueued_jobs only: SlackDmJob do
      patch review_project_devlog_path(@project, @devlog), params: { verdict: "approve" }
    end
  end

  test "a note longer than the cap is refused rather than saved" do
    patch review_project_devlog_path(@project, @devlog),
          params: { verdict: "approve", devlog: { review_note: "a" * 501 } }

    assert_equal "A note on a devlog stops at 500 characters.", flash[:alert]
    assert @devlog.reload.pending?
  end

  test "a devlog param that is not a hash is refused rather than raising" do
    patch review_project_devlog_path(@project, @devlog),
          params: { verdict: "reject", devlog: "nonsense" }

    assert_equal "A devlog goes back with a reason, so the writer knows what was wrong.", flash[:alert]
    assert @devlog.reload.pending?
  end

  # The panel draws every devlog on the page, so the cost of drawing it must not
  # be the number of devlogs on it.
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

  test "only the last answer can be undone" do
    second = create_devlog(@project)
    [ @devlog, second ].each do |devlog|
      patch review_project_devlog_path(@project, devlog),
            params: { verdict: "approve", devlog: { review_note: "Real work." } }
    end

    delete undo_review_project_devlog_path(@project, @devlog)

    assert_equal "That answer can no longer be undone.", flash[:alert]
    assert @devlog.reload.approved?
    # And the button is not offered on it either.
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

    assert_equal "That answer can no longer be undone.", flash[:alert]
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

  test "the filter keeps the verdicts and the reviewer comments, not the paperwork" do
    get review_project_path(@project)

    kept = Ui::TimelineComponent::KEPT_KINDS

    assert_includes kept, "approved"
    assert_includes kept, "rejected"
    assert_includes kept, "commented"
    assert_not_includes kept, "edited"
    assert_select "[data-timeline-filter-keep-value=?]", kept.to_json
  end
end
