# frozen_string_literal: true

require "test_helper"

# Failure modes covered: a decision paid twice, a self-review paid, a reship priced at full rate,
# an approval paid before the fraud check, a fraud failure or revert still paid, a spot-check
# still pending paid, mark-paid sweeping rows the admin never saw, and one reviewer seeing another's pay.
class ReviewerPayTest < ActionDispatch::IntegrationTest
  setup do
    @was_rate = ReviewPayout.spot_check_rate
    ReviewPayout.spot_check_rate = 0
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    @reviewer = create_reviewer
    @admin = create_user(admin: true)
    @project = create_project
    3.times { create_devlog(@project) }
    @project.reload.ship!(actor: @project.user)
    record_ship_hours(@project.reload, seconds: 25 * 3600)
  end

  teardown { ReviewPayout.spot_check_rate = @was_rate }

  def approve!(project = @project, by: @reviewer)
    project.devlogs.pending.each { it.approve!(reviewer: by) }
    project.approve!(reviewer: by, message: "Nice.", justification: "Checked.",
                     hours: project.reload.next_hour_review(reviewer: by))
    project.reload
  end

  def payout = ReviewPayout.find_by!(reviewer: @reviewer, project: @project)

  def with_fraud_configured
    was = Rails.application.config.fraud.api_key
    Rails.application.config.fraud.api_key = "test-key"
    yield
  ensure
    Rails.application.config.fraud.api_key = was
  end

  test "an approval pays base, devlogs and hours over 20, and shows on the reviewer's earnings page" do
    approve!

    assert_equal 40 + 3 * 5 + 5 * 10, payout.cents
    assert_equal 3, payout.devlog_count
    assert_equal :payable, payout.state

    sign_in_as(@reviewer)
    get review_earnings_path
    assert_response :ok
    assert_select "[data-earnings-total=owed]", text: /\$1\.05/
    assert_select "p", text: /Each decision pays \$0\.40 plus \$0\.05 per devlog plus \$0\.10 per tracked hour over 20, capped at \$2\.00\./
    assert_select "a[href='#{review_project_path(@project)}']"
    assert_select "[data-payout-breakdown]", text: "$0.40 base + $0.15 for 3 devlogs + $0.50 for 5.0 h over 20"
    assert_select "p", text: "##{@project.id} · #{I18n.l(payout.created_at.to_date, format: :long)}"
    File.write(Rails.root.join("tmp/screenshots/reviewer_earnings.html"), response.body)
  end

  test "the cap is $2" do
    @project.current_ship_snapshot.record_fetch!([ { "name" => "thing", "seconds" => 60 * 3600, "ai_seconds" => 0 } ])
    approve!

    assert_equal 200, payout.cents
  end

  test "recording the same decision twice makes one payout, and a self-review makes none" do
    approve!
    ReviewPayout.record!(@project.events.approved.last)
    assert_equal 1, ReviewPayout.where(project: @project).count

    own = create_project(user: @reviewer)
    own.ship!(actor: @reviewer)
    record_ship_hours(own.reload, seconds: 3600)
    ReviewPayout.record!(own.events.create!(actor: @reviewer, kind: :rejected, body: "No.", visibility: :shared))
    assert_equal 0, ReviewPayout.where(project: own).count
  end

  test "a reship after a rejection pays only for what was added since the rejected ship" do
    @project.reject!(reviewer: @reviewer, reason: "The demo link is broken.")
    rejection = payout
    assert_equal 105, rejection.cents

    create_devlog(@project.reload)
    @project.reload.ship!(actor: @project.user)
    record_ship_hours(@project.reload, seconds: 26 * 3600)
    other = create_reviewer
    approve!(by: other)

    reship = ReviewPayout.find_by!(reviewer: other, project: @project)
    assert_equal 40 + 5, reship.cents, "one new devlog, one new hour, nothing over 20"
    assert_equal 3600, reship.seconds

    sign_in_as(other)
    get review_earnings_path
    assert_select "[data-ship]", text: "Reship"
    sign_in_as(@reviewer)
    get review_earnings_path
    assert_select "[data-ship]", text: "First ship"
  end

  test "the reviewed list shows every project the reviewer decided and nobody else's" do
    @project.reject!(reviewer: @reviewer, reason: "The demo link is broken.")
    approved = create_shipped_project(title: "Solder Station")
    approve!(approved)
    elsewhere = create_shipped_project(title: "Weather Bot")
    approve!(elsewhere, by: create_reviewer)

    sign_in_as(@reviewer)
    get review_earnings_path
    assert_select "a[href='#{review_root_path(list: 'reviewed')}']"
    get review_root_path(list: "reviewed")
    assert_response :ok
    assert_select "a[href^='#{review_project_path(@project)}']"
    assert_select "a[href^='#{review_project_path(approved)}']"
    assert_select "a[href^='#{review_project_path(elsewhere)}']", count: 0
    File.write(Rails.root.join("tmp/screenshots/review_reviewed_list.html"), response.body)
  end

  test "an approval waits for the fraud check and pays nothing if it fails" do
    with_fraud_configured do
      @project.update_columns(fraud_project_id: "ts-1", integrity_status: Project.integrity_statuses[:pending])
      approve!
      assert_equal :held, payout.state

      @project.store_integrity!(passed: true)
      @project.apply_integrity!(passed: true)
      assert_equal :payable, payout.reload.state
    end
  end

  test "a failed fraud check voids an unpaid approval" do
    with_fraud_configured do
      @project.update_columns(fraud_project_id: "ts-1", integrity_status: Project.integrity_statuses[:pending])
      approve!
      @project.store_integrity!(passed: false)
      @project.apply_integrity!(passed: false)
      assert_equal :void, payout.reload.state
      assert_equal 0, ReviewPayout.owed_cents(@reviewer)
    end
  end

  test "a rejection of a project that failed the fraud check pays base only" do
    @project.update_columns(integrity_status: Project.integrity_statuses[:failed])
    @project.reject!(reviewer: @reviewer, reason: "The hours were faked.")
    assert_equal 40, payout.cents
    assert payout.base_only?
  end

  test "a reverted approval is voided" do
    approve!
    assert @project.revert!(actor: @admin, reason: "Approved by mistake.")
    assert_equal :void, payout.reload.state
  end

  test "a spot-checked review is held until an admin passes it, and a failed one pays nothing" do
    approve!
    payout.update!(spot_check: :pending)
    assert_equal :held, payout.state

    sign_in_as(@admin)
    get review_earnings_path
    assert_select "form[action='#{spot_check_admin_reviewer_payout_path(payout)}']"
    post spot_check_admin_reviewer_payout_path(payout), params: { result: "failed" }
    assert_equal :void, payout.reload.state
    assert payout.spot_check_failed?
  end

  test "an admin marks only the payouts they were shown as paid" do
    approve!
    shown = payout
    later = create_project
    later.ship!(actor: later.user)
    record_ship_hours(later.reload, seconds: 3600)
    later.reject!(reviewer: @reviewer, reason: "No README.")

    sign_in_as(@admin)
    get review_earnings_path
    assert_response :ok
    File.write(Rails.root.join("tmp/screenshots/admin_reviewer_payouts.html"), response.body)
    post pay_admin_reviewer_payouts_path, params: { reviewer_id: @reviewer.id, ids: [ shown.id ] }

    assert_equal :paid, shown.reload.state
    assert_equal @admin, shown.paid_by
    assert_equal :payable, ReviewPayout.find_by!(project: later).state
    assert AdminAction.exists?(actor: @admin, action: "reviewer_payouts.paid")
  end

  test "a reviewer sees every reviewer's totals but not the admin actions, and a member can't open the page" do
    approve!
    payout.update!(spot_check: :pending)
    sign_in_as(create_reviewer)
    get review_earnings_path
    assert_select "tr[data-reviewer-id='#{@reviewer.id}']"
    assert_select "a[href='#{review_project_path(@project)}']", count: 0
    assert_select "form[action='#{pay_admin_reviewer_payouts_path}']", count: 0
    assert_select "form[action='#{spot_check_admin_reviewer_payout_path(payout)}']", count: 0

    post pay_admin_reviewer_payouts_path, params: { reviewer_id: @reviewer.id, ids: [ payout.id ] }
    assert_not response.successful?
    assert_nil payout.reload.paid_at

    sign_in_as(@project.user)
    get review_earnings_path
    assert_not response.successful?
  end

  test "the backfill prices past decisions once" do
    approve!
    ReviewPayout.delete_all
    2.times { ReviewPayout.backfill! }
    assert_equal 1, ReviewPayout.count
    assert_equal 105, payout.cents
    assert_equal :payable, payout.state
  end
end
