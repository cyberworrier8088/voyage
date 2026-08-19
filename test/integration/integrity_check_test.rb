# frozen_string_literal: true

require "test_helper"

# The two stages a submission has to pass — a reviewer's verdict and Joe's
# integrity check — and the reward that only moves once both are in.
class IntegrityCheckTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  # The DMs enqueued by the block, the same shape as NoticesTest reads them.
  def messages_from
    already = enqueued_jobs.size
    yield
    enqueued_jobs.drop(already)
                 .select { |job| job["job_class"] == "SlackDmJob" }
                 .map { |job| job["arguments"].first.symbolize_keys }
  end

  setup do
    @project = create_shipped_project(repo_url: "https://example.com/repo")
    @project.update_columns(fraud_project_id: "joe-1", integrity_status: Project.integrity_statuses[:pending])
    @user = @project.user
  end

  def approve!(project = @project)
    project.approve!(reviewer: create_user(admin: true), message: "Good.", justification: nil)
  end

  def paid?(project = @project)
    LedgerEntry.exists?(user: project.user, kind: :approved, source: project)
  end

  def post_outcome(status: "approved", token: nil, header: nil, **extra)
    post fraud_webhook_path(token),
         params: { event: "outcome.set", projectId: "joe-1",
                   outcome: { status: status, trustScore: 88,
                              reason: "Looks fine.", reviewedAt: "2026-08-19T10:00:00Z" }.merge(extra) },
         headers: header ? { "X-Webhook-Token" => header } : {},
         as: :json
  end

  test "an approval pays nothing while the integrity check is pending" do
    approve!

    assert @project.reload.approved?
    assert_not paid?
    assert_nil @project.released_at
  end

  test "the webhook releases the reward once a verdict is already in" do
    approve!

    sent = messages_from { post_outcome }.select { |m| m[:category] == "verdict" }

    assert_equal 1, sent.size
    assert_match(/through both stages/, sent.sole[:text])
    assert_response :success
    assert @project.reload.integrity_passed?
    assert_equal 88, @project.integrity_trust_score
    assert @project.released_at
    assert paid?
  end

  test "a verdict after the check releases the reward without a second message" do
    post_outcome

    assert @project.reload.integrity_passed?
    assert_not paid?

    sent = messages_from { approve! }.select { |m| m[:category] == "verdict" }

    assert_equal 1, sent.size

    assert @project.reload.released_at
    assert paid?
  end

  test "a passed check on its own says so and pays nothing" do
    sent = messages_from { post_outcome }.sole

    assert_not paid?
    assert_match(/passed the integrity check/, sent[:text])
  end

  test "a failed check flags the submission for an admin" do
    post_outcome(status: "rejected")

    @project.reload
    assert @project.integrity_failed?
    assert @project.flagged?
    assert_not_includes Project.awaiting_review, @project
    assert_match(/integrity check did not pass/, @project.events.last.body)
  end

  test "a failed check keeps the reward held after an approval" do
    post_outcome(status: "rejected")
    approve!

    assert_not paid?
    assert_nil @project.reload.released_at
  end

  test "the same outcome twice pays once" do
    approve!
    post_outcome
    post_outcome

    assert_equal 1, LedgerEntry.where(user: @user, kind: :approved, source: @project).count
  end

  test "an outcome for a project nobody has heard of is accepted and ignored" do
    post fraud_webhook_path, params: { event: "outcome.set", projectId: "nope",
                                       outcome: { status: "approved" } }, as: :json

    assert_response :success
  end

  test "the webhook refuses a request without the token" do
    with_fraud(webhook_token: "s3cret") do
      post_outcome

      assert_response :unauthorized
      assert @project.reload.integrity_pending?
    end
  end

  test "the webhook takes the fraud API key when no token is set for it" do
    # What the initializer wires up: FRAUD_WEBHOOK_TOKEN only exists to
    # override the key Joe already has.
    with_fraud(api_key: "joe-key", webhook_token: "joe-key") do
      post_outcome(token: "joe-key")

      assert_response :ok
    end
  end

  test "the webhook accepts the token in the path" do
    with_fraud(webhook_token: "s3cret") do
      post_outcome(token: "s3cret")

      assert_response :success
      assert @project.reload.integrity_passed?
    end
  end

  test "the webhook accepts the token in a header" do
    with_fraud(webhook_token: "s3cret") do
      post_outcome(header: "s3cret")

      assert_response :success
      assert @project.reload.integrity_passed?
    end
  end

  # What WebhookTokenInPath is for: by the time anything can log the path, the
  # secret is not in it. See test/lib/webhook_token_in_path_test.rb.
  test "a token sent in the path is out of the path by the time the app sees it" do
    with_fraud(webhook_token: "s3cret") do
      post_outcome(token: "s3cret")

      assert_response :success
      assert_equal "/webhooks/fraud/outcome", request.path
      assert_not_includes request.filtered_path, "s3cret"
    end
  end

  test "the webhook refuses everything when the deployment says it is off" do
    with_fraud(webhook_token: "s3cret", webhook_disabled: true) do
      post_outcome(token: "s3cret")

      assert_response :unauthorized
      assert @project.reload.integrity_pending?
    end
  end

  test "a malformed timestamp is a missing one rather than a 500" do
    post_outcome(reviewedAt: "sometime on tuesday")

    assert_response :success
    assert @project.reload.integrity_passed?
    assert @project.integrity_checked_at
  end

  test "the webhook stops answering a flood" do
    301.times { post_outcome(status: "rejected") }

    assert_response :too_many_requests
  end

  test "a participant sees both stages on their submission" do
    sign_in_as @user
    get project_path(@project)

    assert_response :success
    assert_select "body", text: /Integrity check/
    assert_select "body", text: /time tracked against a submission is legitimate/
  end
end
