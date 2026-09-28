# frozen_string_literal: true

require "test_helper"

class SlackDmJobTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  setup do
    Rails.application.config.slack.token = "xoxb-test"
    @user = create_user(slack_id: "U1")
  end

  teardown { Rails.application.config.slack.token = nil }

  BLOCKS = [ { "type" => "section", "text" => { "type" => "mrkdwn", "text" => "Something happened." } } ].freeze

  def run_job(**overrides)
    SlackDmJob.perform_now(
      **{ user_id: @user.id, category: "welcome", text: "Something happened.", blocks: BLOCKS }.merge(overrides)
    )
  end

  def posted_body
    body = nil
    stub_request(:post, slack_url("chat.postMessage"))
      .with(query: hash_including({}))
      .to_return do |request|
        body = JSON.parse(request.body)
        { status: 200, body: { ok: true, ts: "1" }.to_json,
          headers: { "Content-Type" => "application/json" } }
      end

    yield
    body
  end

  test "posts the rendered blocks with their fallback text" do
    body = posted_body { run_job }

    assert_equal "U1", body["channel"]
    assert_equal "Something happened.", body["text"]
    assert_equal BLOCKS, body["blocks"]
  end

  test "a job enqueued before notices had blocks still sends its text and link" do
    body = posted_body { run_job(blocks: nil, path: "/home", title: "Old title") }

    assert_equal "Something happened.\n\n#{Rails.application.config.app_url}/home", body["text"]
    assert_nil body["blocks"]
  end

  test "an opt-out between enqueue and run stops the send" do
    @user.update!(slack_dms: false)
    stub = stub_slack("chat.postMessage", ok: true, ts: "1")

    run_job

    assert_not_requested stub
  end

  test "an account deleted between enqueue and run is not an error" do
    assert_nothing_raised { run_job(user_id: @user.id + 10_000) }
  end

  test "nobody to send to is a log line rather than a failure" do
    user = create_user(slack_checked_at: Time.current)
    stub = stub_slack("chat.postMessage", ok: true, ts: "1")

    assert_nothing_raised { run_job(user_id: user.id) }
    assert_not_requested stub
  end

  test "a participant who is not in the workspace does not fail the job" do
    stub_slack("chat.postMessage", ok: false, error: "users_not_found")

    assert_nothing_raised { run_job }
  end

  test "a broken token is retried rather than treated as a missing person" do
    stub_slack("chat.postMessage", ok: false, error: "invalid_auth")

    assert_enqueued_jobs 1, only: SlackDmJob do
      assert_nothing_raised { run_job }
    end
  end

  test "a missing token discards rather than retrying forever" do
    Rails.application.config.slack.token = nil

    perform_enqueued_jobs do
      assert_nothing_raised { SlackDmJob.perform_later(user_id: @user.id, category: "welcome", text: "hi", path: "/home") }
    end
  end

  test "the rate limit backoff comes from the workspace" do
    stub_slack("chat.postMessage", { ok: false, error: "ratelimited" },
               status: 429, headers: { "Retry-After" => "17" })

    freeze_time do
      assert_enqueued_with(job: SlackDmJob, at: 17.seconds.from_now) { run_job }
    end
  end

  test "a DM that has been rate limited all day stops being requeued" do
    stub_slack("chat.postMessage", { ok: false, error: "ratelimited" }, status: 429)

    job = SlackDmJob.new(user_id: @user.id, category: "welcome", text: "hi", path: "/home")
    job.executions = SlackDmJob::RATE_LIMIT_ATTEMPTS

    assert_no_enqueued_jobs only: SlackDmJob do
      assert_nothing_raised { job.perform_now }
    end
  end
end
