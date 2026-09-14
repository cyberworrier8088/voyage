# frozen_string_literal: true

require "test_helper"

module Fraud
  class SubmitterTest < ActiveSupport::TestCase
    test "sends the submission and records the id Joe gives back" do
      project = create_shipped_project(user: connected_user, hackatime_names: %w[alpha beta],
                                       repo_url: "https://example.com/repo")
      stub_fraud_create({ "id" => "joe-9", "status" => "pending" })

      with_fraud { Submitter.call(project) }

      assert_requested :post, fraud_projects_url do |request|
        body = JSON.parse(request.body)
        body["organizerPlatformId"] == "voyage-#{project.id}" &&
          body["hackatimeProjects"] == %w[alpha beta] &&
          body["submitter"] == { "hackatimeId" => 42 }
      end
      assert_equal "joe-9", project.reload.fraud_project_id
      assert project.integrity_pending?
    end

    test "sends nothing when the user has no Hackatime id, even with a Slack id" do
      project = create_shipped_project(user: create_user(slack_id: "U123"),
                                       repo_url: "https://example.com/repo")

      with_fraud { assert_nil Submitter.call(project) }

      assert project.reload.integrity_unchecked?
      assert_not_requested :post, fraud_projects_url
      assert ErrorReport.open.where(subject: project).where.not(message: nil).exists?
    end

    test "sends the demo link as the code link when there is no repository" do
      project = create_shipped_project(user: connected_user, demo_url: "https://example.com/demo")
      project.update_columns(repo_url: nil)
      stub_fraud_create

      with_fraud { Submitter.call(project) }

      assert_requested(:post, fraud_projects_url) do |r|
        JSON.parse(r.body)["codeLink"] == "https://example.com/demo"
      end
    end

    test "sends nothing when there is no link at all" do
      project = create_shipped_project
      project.update_columns(repo_url: nil, demo_url: nil)

      with_fraud { Submitter.call(project) }

      assert project.reload.integrity_unchecked?
    end

    test "sends nothing when Joe is not configured" do
      project = create_shipped_project(repo_url: "https://example.com/repo")

      Submitter.call(project)

      assert project.reload.integrity_unchecked?
    end

    test "a refusal from Joe leaves the submission alone" do
      project = create_shipped_project(repo_url: "https://example.com/repo")
      stub_fraud_create({ "message" => "bad key" }, status: 401)

      with_fraud { assert_nil Submitter.call(project) }

      assert project.reload.integrity_unchecked?
    end

    test "a reship keeps the answer that has already come back" do
      project = create_shipped_project(repo_url: "https://example.com/repo")
      project.record_integrity!(passed: true)
      stub_fraud_create({ "id" => "joe-1", "status" => "approved" })

      with_fraud { Submitter.call(project) }

      assert project.reload.integrity_passed?
    end
  end
end
