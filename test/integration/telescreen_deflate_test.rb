# frozen_string_literal: true

require "test_helper"

class TelescreenDeflateTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  FIELD = "hoursToDeflateTest"

  setup do
    @project = create_shipped_project(repo_url: "https://example.com/repo")
    @project.update_columns(fraud_project_id: "ts-1", integrity_status: Project.integrity_statuses[:pending])
    @admin = create_user(admin: true)
    @was_field = Rails.application.config.fraud.deflate_field
    Rails.application.config.fraud.deflate_field = FIELD
  end

  teardown { Rails.application.config.fraud.deflate_field = @was_field }

  def approve!(seconds: 10 * 3600, by: @admin)
    record_ship_hours(@project, seconds: seconds)
    @project.approve!(reviewer: by, message: "Good.", justification: nil,
                      hours: @project.next_hour_review(reviewer: by))
    @project.reload
  end

  def post_outcome(hours: nil, status: "approved", at: "2026-12-10T10:00:00Z")
    post fraud_webhook_path,
         params: { event: "outcome.set", projectId: "ts-1",
                   outcome: { status: status, trustScore: 6, reason: "Some padding.", reviewedAt: at,
                              reviewFields: hours ? { FIELD => hours } : {} } },
         as: :json
    assert_response :ok
    @project.reload
  end

  def approve_deduction(hours)
    post review_project_deduction_path(@project), params: { deduction: { hours: hours } }
    @project.reload
  end

  def assert_linked_to_project
    path = review_project_path(@project)
    assert_select "a[href='#{path}'], a[href^='#{path}?']"
  end

  def paid_coins = LedgerEntry.where(user: @project.user, kind: :approved, source: @project).sum(:coins)

  test "hours to deflate hold an approved payout until an admin approves the deduction on the review page" do
    approve!
    post_outcome(hours: 4)

    assert @project.integrity_deduction_pending?
    assert_equal 4 * 3600, @project.integrity_deflate_seconds
    assert @project.flagged?
    assert_equal 0, paid_coins

    sign_in_as(@admin)
    get review_project_path(@project)
    assert_select "input[name='deduction[hours]'][value='6.0']"
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/telescreen_deduction_review.html"), response.body)

    approve_deduction("6.0")

    assert @project.integrity_passed?
    assert @project.reward_released?
    assert_not @project.flagged?
    assert_equal 6.0, @project.approved_hours
    assert_equal ShopItem.coins_for_hours(6.0), paid_coins
  end

  test "a deduction on a round already submitted to Unified is approved, with a note to change the Unified record" do
    approve!
    @project.deduction_round.update_columns(airtable_record_id: "rec1", exported_at: Time.current,
                                            unified_submitted_at: Time.current)
    post_outcome(hours: 4)
    config = Rails.application.config.airtable
    was_base = config.ysws_base_id
    config.ysws_base_id = "appYsws"
    record_url = airtable_url("/v0/appYsws/#{ERB::Util.url_encode(config.ysws_table)}/rec1")
    stub_airtable(record_url, { "id" => "rec1" })

    sign_in_as(@admin)
    with_airtable { approve_deduction("6.0") }

    assert @project.integrity_passed?
    assert @project.reward_released?
    assert_equal 6.0, @project.approved_hours
    assert_match(/Unified DB record/, flash[:notice])
    assert_requested :patch, record_url
  ensure
    config.ysws_base_id = was_base
  end

  test "the hold doesn't depend on Telescreen being configured" do
    approve!
    post_outcome(hours: 4)

    assert_not Fraud::Client.configured?
    assert @project.integrity_blocking?
    assert_not @project.release_reward!
  end

  test "an outcome with hours to deflate moves a queued ship to the flagged list" do
    post_outcome(hours: 2.5)

    assert @project.flagged?
    reviewer = create_reviewer
    sign_in_as(reviewer)
    get review_root_path(list: "flagged")
    assert_linked_to_project
    assert_not @project.decidable_by?(reviewer)
  end

  test "an approved ship waiting on a deduction stays in the flagged list" do
    approve!
    post_outcome(hours: 4)

    sign_in_as(create_reviewer)
    get review_root_path(list: "flagged")
    assert_linked_to_project
  end

  test "an admin tagging a reviewer on a flagged ship hands it to that reviewer" do
    post_outcome(hours: 2)
    reviewer = create_reviewer

    sign_in_as(@admin)
    patch review_project_assignment_path(@project), params: { assignment: { reviewer_ids: [ reviewer.id ] } }

    assert @project.reload.decidable_by?(reviewer)
    sign_in_as(reviewer)
    get review_root_path
    assert_linked_to_project
  end

  test "a reviewer can't tag anyone on a flagged ship" do
    post_outcome(hours: 2)
    reviewer = create_reviewer

    sign_in_as(reviewer)
    patch review_project_assignment_path(@project), params: { assignment: { reviewer_ids: [ reviewer.id ] } }

    assert_empty @project.reload.assigned_reviewers
    assert_not @project.decidable_by?(reviewer)
  end

  test "a tag from before the flag doesn't hand the ship over" do
    reviewer = create_reviewer
    @project.retag!(actor: reviewer, reviewers: [ reviewer ])
    travel 1.second
    post_outcome(hours: 2)

    assert_not @project.decidable_by?(reviewer)
  end

  test "a reviewer sees the proposed deduction but can't approve it" do
    approve!
    post_outcome(hours: 4)
    reviewer = create_reviewer

    sign_in_as(reviewer)
    get review_project_path(@project)
    assert_select "h2, h3", text: "Hours deduction"
    assert_select "input[name='deduction[hours]']", count: 0

    approve_deduction("6.0")
    assert @project.integrity_deduction_pending?
    assert_not @project.reward_released?
  end

  test "a reviewer an admin tags on the flagged ship approves the deduction" do
    approve!
    post_outcome(hours: 4)
    reviewer = create_reviewer
    sign_in_as(@admin)
    patch review_project_assignment_path(@project), params: { assignment: { reviewer_ids: [ reviewer.id ] } }

    sign_in_as(reviewer)
    get review_project_path(@project)
    assert_select "input[name='deduction[hours]'][value='6.0']"
    approve_deduction("6.0")

    assert @project.integrity_passed?
    assert @project.reward_released?
    assert_equal 6.0, @project.approved_hours
  end

  test "the owner can't approve a deduction on their own project, even as an admin" do
    @project.user.update!(role: :admin)
    approve!(by: create_user(admin: true))
    post_outcome(hours: 4)

    sign_in_as(@project.user)
    approve_deduction("6.0")

    assert @project.integrity_deduction_pending?
  end

  test "zero or absent hours to deflate pass the check as before" do
    approve!
    post_outcome(hours: 0)

    assert @project.integrity_passed?
    assert @project.reward_released?
  end

  test "no field key configured means no hold" do
    Rails.application.config.fraud.deflate_field = nil
    approve!
    post_outcome(hours: 4)

    assert @project.integrity_passed?
    assert @project.reward_released?
  end

  test "the same outcome delivered again after the admin approved changes nothing" do
    approve!
    post_outcome(hours: 4)
    sign_in_as(@admin)
    approve_deduction("6.0")

    post_outcome(hours: 4)

    assert @project.integrity_passed?
    assert @project.reward_released?
  end

  def post_cleared(at:)
    post fraud_webhook_path, params: { event: "outcome.cleared", projectId: "ts-1", clearedAt: at }, as: :json
    assert_response :ok
    @project.reload
  end

  test "an outcome decided again after an approved deduction proposes the cut from the hours before it" do
    approve!
    post_outcome(hours: 4)
    sign_in_as(@admin)
    approve_deduction("6.0")

    post_cleared(at: "2026-12-11T10:00:00Z")
    post_outcome(hours: 4, at: "2026-12-11T11:00:00Z")

    assert @project.integrity_deduction_pending?
    assert_equal 6 * 3600, @project.proposed_deduction_seconds
    approve_deduction("6.0")
    assert @project.integrity_passed?
    assert_equal 6.0, @project.approved_hours
    assert_equal ShopItem.coins_for_hours(6.0), LedgerEntry.where(user: @project.user, source: @project).sum(:coins)
  end

  test "a smaller deduction decided later restores the hours the first one cut" do
    approve!
    post_outcome(hours: 4)
    sign_in_as(@admin)
    approve_deduction("6.0")

    post_cleared(at: "2026-12-11T10:00:00Z")
    post_outcome(hours: 2, at: "2026-12-11T11:00:00Z")

    assert_equal 8 * 3600, @project.proposed_deduction_seconds
    approve_deduction("8.0")
    assert_equal 8.0, @project.reload.approved_hours
    assert_equal ShopItem.coins_for_hours(8.0), LedgerEntry.where(user: @project.user, source: @project).sum(:coins)
  end

  test "an approved deduction takes the same hours off the reviewer's pay, and a later smaller one gives them back" do
    was_rate = ReviewPayout.spot_check_rate
    ReviewPayout.spot_check_rate = 0
    reviewer = create_reviewer
    approve!(seconds: 30 * 3600, by: reviewer)
    payout = ReviewPayout.find_by!(project: @project, reviewer: reviewer)
    devlogs = payout.devlog_count * ReviewPayout::DEVLOG_CENTS
    assert_equal 40 + devlogs + 100, payout.cents

    post_outcome(hours: 4)
    sign_in_as(@admin)
    approve_deduction("26.0")
    assert_equal 26 * 3600, payout.reload.seconds
    assert_equal 40 + devlogs + 60, payout.cents
    assert_equal :payable, payout.state

    post_cleared(at: "2026-12-11T10:00:00Z")
    post_outcome(hours: 2, at: "2026-12-11T11:00:00Z")
    approve_deduction("28.0")
    assert_equal 40 + devlogs + 80, payout.reload.cents
  ensure
    ReviewPayout.spot_check_rate = was_rate
  end

  test "clearing an outcome that proposed a deduction lowers the deduction flag" do
    approve!
    post_outcome(hours: 4)
    assert @project.flagged?

    post_cleared(at: "2026-12-11T10:00:00Z")

    assert @project.integrity_pending?
    assert_not @project.flagged?
  end

  test "approving the deduction leaves a flag raised for another reason" do
    approve!
    @project.flag!(actor: create_reviewer, body: "The demo is someone else's.")
    post_outcome(hours: 4)

    sign_in_as(@admin)
    approve_deduction("6.0")

    assert @project.integrity_passed?
    assert @project.flagged?
  end

  test "a hand release can't skip a pending deduction" do
    approve!
    post_outcome(hours: 4)

    assert_not @project.release_by!(actor: @admin, reason: "Looks fine.")
    assert_not @project.reload.reward_released?
  end

  def with_ysws
    config = Rails.application.config.airtable
    was = config.ysws_base_id
    config.ysws_base_id = "appYsws"
    with_airtable { yield }
  ensure
    config.ysws_base_id = was
  end

  def deflation_cell
    Airtable::YswsRow.for(@project.deduction_round)[Airtable::YswsRow::DEFLATION_FIELD]
  end

  test "the row written after an approved deduction names the fraud review and leaves the reviewer's adjustment alone" do
    approve!
    post_outcome(hours: 4)
    sign_in_as(@admin)
    approve_deduction("6.0")

    cell = deflation_cell
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/telescreen_deduction_row.txt"), cell)

    assert_includes cell, "Reviewer adjustment: none, approved for the full 10.00h reviewed"
    assert_includes cell, "Fraud review:Telescreen proposed removing 4.00h, " \
                          "approved hours changed from 10.00h to 6.00h"
    assert cell.end_with?("Approved: 6.00h")
  end

  test "the row keeps the reviewer's own adjustment and reason apart from the deduction" do
    record_ship_hours(@project, seconds: 10 * 3600)
    review = @project.next_hour_review(reviewer: @admin)
    review.assign_attributes(approved_seconds: 9 * 3600, justification: "One hour was idle.")
    @project.approve!(reviewer: @admin, message: "Good.", justification: nil, hours: review)
    post_outcome(hours: 4)
    sign_in_as(@admin)
    approve_deduction("5.0")

    cell = deflation_cell

    assert_includes cell, "Reviewer adjustment: 9.00h of 10.00h reviewed approved (-1.00h): One hour was idle."
    assert_includes cell, "approved hours changed from 9.00h to 5.00h"
  end

  test "the row says when a proposed deduction was approved at the full hours" do
    approve!
    post_outcome(hours: 4)
    sign_in_as(@admin)
    approve_deduction("10.0")

    assert_includes deflation_cell, "Fraud review:Telescreen proposed removing 4.00h, " \
                                    "approved hours not changed"
    assert_includes deflation_cell, "Approved: 10.00h"
  end

  test "the row lists each deduction when the outcome was decided again" do
    approve!
    post_outcome(hours: 4)
    sign_in_as(@admin)
    approve_deduction("6.0")
    post_cleared(at: "2026-12-11T10:00:00Z")
    post_outcome(hours: 2, at: "2026-12-11T11:00:00Z")
    approve_deduction("8.0")

    cell = deflation_cell

    assert_includes cell, "Fraud review:approved hours changed from 10.00h to 6.00h\n" \
                          "Fraud review:Telescreen proposed removing 2.00h, " \
                          "approved hours changed from 6.00h to 8.00h"
    assert_includes cell, "Reviewer adjustment: none, approved for the full 10.00h reviewed"
  end

  test "a deduction approved after the row was exported rewrites the hours and the deflation cell" do
    approve!
    post_outcome
    @project.deduction_round.update_columns(airtable_record_id: "rec1", exported_at: Time.current)
    post_cleared(at: "2026-12-11T10:00:00Z")
    post_outcome(hours: 4, at: "2026-12-11T11:00:00Z")
    record_url = airtable_url("/v0/appYsws/#{ERB::Util.url_encode(Rails.application.config.airtable.ysws_table)}/rec1")
    stub_airtable(record_url, { "id" => "rec1" })

    sign_in_as(@admin)
    with_ysws { approve_deduction("6.0") }

    assert_equal 6.0, @project.approved_hours
    assert_requested(:patch, record_url) do |request|
      fields = JSON.parse(request.body)["fields"]
      fields["Optional - Override Hours Spent"] == 6.0 &&
        fields[Airtable::YswsRow::DEFLATION_FIELD].include?(
          "Fraud review:Telescreen proposed removing 4.00h, approved hours changed from 10.00h to 6.00h"
        ) &&
        fields[Airtable::YswsRow::DEFLATION_FIELD].end_with?("Approved: 6.00h")
    end
  end

  test "a deduction approved at the standing hours after the row was exported rewrites the deflation cell only" do
    approve!
    post_outcome
    # Submitted to Unified as well: the row in the YSWS table is still rewritten.
    @project.deduction_round.update_columns(airtable_record_id: "rec1", exported_at: Time.current,
                                            unified_submitted_at: Time.current)
    post_cleared(at: "2026-12-11T10:00:00Z")
    post_outcome(hours: 4, at: "2026-12-11T11:00:00Z")
    record_url = airtable_url("/v0/appYsws/#{ERB::Util.url_encode(Rails.application.config.airtable.ysws_table)}/rec1")
    stub_airtable(record_url, { "id" => "rec1" })

    sign_in_as(@admin)
    with_ysws { approve_deduction("10.0") }

    assert @project.reward_released?
    assert_requested(:patch, record_url) do |request|
      fields = JSON.parse(request.body)["fields"]
      fields.keys == [ Airtable::YswsRow::DEFLATION_FIELD ] &&
        fields[Airtable::YswsRow::DEFLATION_FIELD].include?(
          "Fraud review:Telescreen proposed removing 4.00h, approved hours not changed"
        )
    end
  end

  test "Airtable being down doesn't stop a deduction approved at the standing hours from paying out" do
    approve!
    post_outcome
    @project.deduction_round.update_columns(airtable_record_id: "rec1", exported_at: Time.current)
    post_cleared(at: "2026-12-11T10:00:00Z")
    post_outcome(hours: 4, at: "2026-12-11T11:00:00Z")
    stub_airtable(airtable_url("/v0/appYsws/#{ERB::Util.url_encode(Rails.application.config.airtable.ysws_table)}/rec1"),
                  {}, status: 500)

    sign_in_as(@admin)
    with_ysws { approve_deduction("10.0") }

    assert @project.integrity_passed?
    assert @project.reward_released?
  end

  test "a reship drops the proposed deduction" do
    approve!
    post_outcome(hours: 4)
    sign_in_as(@admin)
    approve_deduction("6.0")
    @project.ship!(actor: @project.user)

    assert_nil @project.reload.integrity_deflate_seconds
  end
end
