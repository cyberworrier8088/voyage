# frozen_string_literal: true

require "test_helper"

class TelescreenWithdrawTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  CLAIMED = "This submission was reviewed or claimed for review and cannot be deleted"

  setup do
    @project = create_shipped_project(repo_url: "https://example.com/repo")
    @project.update_columns(fraud_project_id: "ts-1", integrity_status: Project.integrity_statuses[:pending])
    @reviewer = create_reviewer
    clear_enqueued_jobs
  end

  test "rejecting a ship withdraws its unclaimed Telescreen project" do
    stub_fraud_delete("ts-1")
    with_fraud do
      @project.reject!(reviewer: @reviewer, reason: "The demo link is broken.")
      perform_enqueued_jobs(only: FraudWithdrawalJob)
    end

    sent = nil
    assert_requested(:delete, fraud_project_url("ts-1")) do |request|
      sent = JSON.parse(request.body)
      request.headers["Authorization"] == "Bearer ysws_test"
    end
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/telescreen_withdraw_request.json"), JSON.pretty_generate(sent))
    assert_equal @reviewer.display_name, sent["signedOffBy"]
    assert_nil @project.reload.fraud_project_id
    assert @project.integrity_unchecked?
  end

  test "a Telescreen project a fraud reviewer already claimed stays when the ship is rejected" do
    stub_fraud_delete("ts-1", status: 409, body: { "message" => CLAIMED })
    with_fraud do
      @project.reject!(reviewer: @reviewer, reason: "The demo link is broken.")
      perform_enqueued_jobs(only: FraudWithdrawalJob)
    end

    assert_requested(:delete, fraud_project_url("ts-1"))
    assert_equal "ts-1", @project.reload.fraud_project_id
    assert @project.integrity_pending?
  end

  test "a Telescreen project that's already gone counts as withdrawn" do
    stub_fraud_delete("ts-1", status: 404, body: { "message" => "Not found" })
    with_fraud do
      @project.reject!(reviewer: @reviewer, reason: "The demo link is broken.")
      perform_enqueued_jobs(only: FraudWithdrawalJob)
    end

    assert_nil @project.reload.fraud_project_id
    assert @project.integrity_unchecked?
  end

  test "a withdrawal Telescreen refuses outright isn't retried" do
    stub_fraud_delete("ts-1", status: 400, body: { "message" => "Bad request" })
    with_fraud do
      @project.reject!(reviewer: @reviewer, reason: "The demo link is broken.")
      perform_enqueued_jobs(only: FraudWithdrawalJob)
    end

    assert_requested(:delete, fraud_project_url("ts-1"), times: 1)
    assert_no_enqueued_jobs(only: FraudWithdrawalJob)
    assert_equal "ts-1", @project.reload.fraud_project_id
  end

  test "a reship withdraws the Telescreen project the rejected ship still had" do
    @project.reject!(reviewer: @reviewer, reason: "The demo link is broken.")
    stub_fraud_delete("ts-1")

    with_fraud do
      assert @project.reload.ship!(actor: @project.user)
      perform_enqueued_jobs(only: FraudWithdrawalJob)
    end

    assert_requested(:delete, fraud_project_url("ts-1")) do |request|
      JSON.parse(request.body)["signedOffBy"] == @reviewer.display_name
    end
  end

  test "a reship after a hand release leaves the earlier check on Telescreen" do
    record_ship_hours(@project, seconds: 3600)
    @project.approve!(reviewer: @reviewer, message: "Good.", justification: nil,
                      hours: @project.next_hour_review(reviewer: @reviewer))
    with_fraud do
      assert @project.reload.release_by!(actor: create_user(admin: true), reason: "Checked by hand.")
      assert @project.reload.ship!(actor: @project.user)
    end

    assert_no_enqueued_jobs(only: FraudWithdrawalJob)
  end

  test "reopening a withdrawn rejection sends the ship to Telescreen under a new id" do
    @project.user.update!(hackatime_user_id: "42")
    @project.hackatime_links.first.update!(hackatime_project_name: "thing")
    stub_fraud_delete("ts-1")
    stub_fraud_create({ "id" => "ts-2", "created" => true })
    with_fraud do
      @project.reject!(reviewer: @reviewer, reason: "The demo link is broken.")
      perform_enqueued_jobs(only: FraudWithdrawalJob)

      assert @project.reload.reopen_rejection!(actor: create_user(admin: true), reason: "The demo works now.")
      perform_enqueued_jobs(only: FraudSubmissionJob)
    end

    assert_requested(:post, fraud_projects_url) do |request|
      JSON.parse(request.body)["externalId"] == "voyage-#{@project.id}-w1"
    end
    assert_equal "ts-2", @project.reload.fraud_project_id
  end

  test "a ship whose check already has an outcome is not withdrawn" do
    @project.update_columns(integrity_status: Project.integrity_statuses[:passed])

    with_fraud { @project.reject!(reviewer: @reviewer, reason: "The demo link is broken.") }

    assert_no_enqueued_jobs(only: FraudWithdrawalJob)
  end

  test "a ship rejected before it reached Telescreen is never sent" do
    @project.update_columns(fraud_project_id: nil, integrity_status: Project.integrity_statuses[:unchecked])
    @project.reject!(reviewer: @reviewer, reason: "The demo link is broken.")
    stub_fraud_create

    with_fraud { FraudSubmissionJob.perform_now(@project.id) }

    assert_not_requested(:post, fraud_projects_url)
  end

  private

  def fraud_project_url(id) = "#{fraud_projects_url}/#{id}"

  def stub_fraud_delete(id, status: 200, body: { "id" => id, "deleted" => true })
    stub_request(:delete, fraud_project_url(id))
      .to_return(status: status, body: body.to_json, headers: { "Content-Type" => "application/json" })
  end
end
