# frozen_string_literal: true

require "test_helper"

class CircuitPayoutTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup do
    @ada = connected_user(name: "Ada", username: "ada", hackatime_start_on: 60.days.ago.to_date)
    @bex = connected_user(name: "Bex", username: "bex", hackatime_start_on: 60.days.ago.to_date)
    @circuit = create_circuit(@ada, @bex)

    @ada_project = create_shipped_project(user: @ada, hackatime_names: %w[alpha])
    @bex_project = create_shipped_project(user: @bex, hackatime_names: %w[beta])
    record_ship_hours(@ada_project, seconds: 10 * 3600)
    record_ship_hours(@bex_project, seconds: 10 * 3600)

    # A week that ended with both members blue and is waiting on their ships being approved.
    @week = @circuit.weeks.create!(starts_on: CircuitWeek.current_starts_on - 14, status: :pending,
                                   coins_per_member: 5)
    { @ada => @ada_project, @bex => @bex_project }.each do |user, project|
      @week.members.create!(
        user: user, logged_seconds: 6 * 3600, logged_at: 1.week.ago, refreshed_at: 1.week.ago,
        breakdown: [ { "project_id" => project.id, "names" => project.hackatime_links.map(&:hackatime_project_name),
                       "seconds" => 6 * 3600 } ]
      )
    end

    @reviewer = create_reviewer
    sign_in_as @reviewer
  end

  def approve(project, hours: nil)
    params = { verdict: "approve", message: "Approved.", justification: "Commits check out.",
               technical_features: "A parser." }
    params.merge!(approved_hours: hours, hours_justification: "Some of it was setup.") if hours
    post review_project_decision_path(project), params: { review_decision: params }
    assert_redirected_to review_project_path(project)
  end

  def member(user) = @week.members.find_by(user: user).reload

  def circuit_messages
    already = enqueued_jobs.size
    yield
    enqueued_jobs.drop(already).select { |job| job["job_class"] == "SlackDmJob" }
                 .map { |job| job["arguments"].first }
                 .select { |args| args["category"] == "circuit" }
  end

  def header_of(args) = args["blocks"].find { |block| block["type"] == "header" }.dig("text", "text")

  test "the gold and payout messages name the week" do
    week = "week of #{@week.starts_on.strftime('%-d %b')}"

    gold = circuit_messages { approve(@ada_project) }.sole
    paid = circuit_messages { approve(@bex_project) }.find { |args| args["user_id"] == @bex.id }
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/circuit-week-headers.txt"),
               [ gold, paid ].map { |args| args["text"] }.join("\n\n"))

    assert_match(/#{week}/i, gold["text"])
    assert_match(/#{week}/i, header_of(paid))
  end

  test "approval turns a member gold, the second approval pays the week out, a revert claws one back" do
    approve(@ada_project)

    assert member(@ada).gold?
    assert_equal 6 * 3600, member(@ada).approved_seconds
    assert_not member(@bex).gold?
    assert @week.reload.pending?
    assert_equal 0, LedgerEntry.circuit_completed.count
    assert_equal "You're gold for the week of #{@week.starts_on.strftime('%-d %b')}!",
                 @ada.notifications.circuit.last.title

    approve(@bex_project)

    assert @week.reload.completed?
    assert_equal [ 3, 3 ], LedgerEntry.circuit_completed.where(source: @week).pluck(:coins)
    assert_equal 3, @ada.reload.coins - LedgerEntry.where(user: @ada).where.not(kind: :circuit_completed).sum(:coins)
    assert_equal 1, @circuit.reload.current_streak
    assert_equal 1, @circuit.completed_weeks_count
    assert_match(/finished the week/, @bex.notifications.circuit.last.title)

    admin = create_user(admin: true)
    @ada_project.reload.revert!(actor: admin, reason: "The hours were not theirs.")

    assert_not member(@ada).gold?
    assert member(@bex).gold?
    assert_equal(-3, LedgerEntry.circuit_reversed.where(user: @ada, source: @week).sum(:coins))
    assert_equal 0, LedgerEntry.circuit_reversed.where(user: @bex).count
    assert @week.reload.pending?
    assert_equal 0, @circuit.reload.current_streak
    assert_equal 1, @circuit.best_streak
  end

  test "approved hours stay blue until the fraud team's check passes, then the week pays" do
    [ @ada_project, @bex_project ].each do |project|
      project.update_columns(integrity_status: Project.integrity_statuses[:pending])
    end

    approve(@ada_project)
    approve(@bex_project)

    assert_not member(@ada).gold?
    assert_not member(@bex).gold?
    assert_equal 0, LedgerEntry.circuit_completed.count

    @ada_project.reload.store_integrity!(passed: true)
    @ada_project.apply_integrity!(passed: true)
    assert member(@ada).gold?
    assert @week.reload.pending?

    @bex_project.reload.store_integrity!(passed: true)
    @bex_project.apply_integrity!(passed: true)
    assert member(@bex).gold?
    assert @week.reload.completed?
    assert_equal [ 3, 3 ], LedgerEntry.circuit_completed.where(source: @week).pluck(:coins)
  end

  test "the payout grows with the circuit's total approved hours for the week" do
    assert_equal [ 3, 3, 6, 10 ], [ 0, 49.9, 50, 100 ].map { CircuitWeek.coins_for((it * 3600).to_i) }

    [ @ada_project, @bex_project ].each { record_ship_hours(it, seconds: 30 * 3600) }
    @week.members.each do |member|
      member.update!(breakdown: member.breakdown.map { it.merge("seconds" => 25 * 3600) })
    end
    approve(@ada_project)
    approve(@bex_project)

    assert @week.reload.completed?
    assert_equal 50 * 3600, @week.members.sum(:approved_seconds)
    assert_equal [ 6, 6 ], LedgerEntry.circuit_completed.where(source: @week).pluck(:coins)
    assert_equal 6, @week.payout_each
    sign_in_as @ada
    get circuit_path
    follow_redirect!
    assert_includes response.body, "6 coins"
    File.write(Rails.root.join("tmp/screenshots/circuit_tier_payout.html"), response.body)
  end

  test "a member who aged out mid-week isn't paid when the week completes, and the others still are" do
    @bex.update_columns(aged_out: true)

    approve(@ada_project)
    approve(@bex_project)

    assert @week.reload.completed?
    assert_equal [ @ada.id ], LedgerEntry.circuit_completed.where(source: @week).pluck(:user_id)
    get circuit_path
    File.write(Rails.root.join("tmp/screenshots/circuit_aged_out_payout.html"), response.body)
  end

  test "the week paying out feeds a circuit streak step for each member" do
    campaign = create_published_campaign
    campaign.steps.first.update!(kind: :circuit_streak, min_members: 2, descriptor: "Keep it up")
    runs = [ @ada, @bex ].map do |user|
      CampaignEnrollment.start!(user: user, campaign: campaign.reload).tap { it.update!(started_at: 30.days.ago) }
    end

    approve(@ada_project)
    assert runs.none? { it.reload.done?(campaign.steps.first) }

    approve(@bex_project)
    assert runs.all? { it.reload.done?(campaign.steps.first) }
    assert_equal [ @week, @week ], runs.map { it.step_actions.sole.subject }
  end

  test "hours approved at a lower share can leave a member short of gold" do
    approve(@ada_project, hours: 4)

    assert_not member(@ada).gold?
    # 6h logged this week, 4 of 10 tracked hours approved: 2.4h counts.
    assert_equal 8640, member(@ada).approved_seconds
  end

  test "a snapshot that covers only part of the week looks up the covered hours" do
    @ada_project.current_ship_snapshot.update!(window_start_at: @week.starts_at + 3.days)
    stub_request(:get, %r{/api/v1/users/#{@ada.hackatime_user_id}/stats})
      .with(query: hash_including("start_date" => (@week.starts_at + 3.days).utc.iso8601))
      .to_return(status: 200, body: { total_seconds: 5 * 3600 }.to_json,
                 headers: { "Content-Type" => "application/json" })

    approve(@ada_project)

    assert member(@ada).gold?
    assert_equal 5 * 3600, member(@ada).approved_seconds
    assert_equal 5 * 3600, member(@ada).breakdown.first.dig("windows", @ada_project.hour_reviews.live.first.id.to_s)
  end

  def week_at(offset_days, status: :completed)
    @circuit.weeks.create!(starts_on: @week.starts_on + offset_days, status: status, coins_per_member: 5)
  end

  def streak_gem(week)
    [ @ada, @bex ].each { LedgerEntry.grant!(user: it, kind: :circuit_streak_bonus, source: week) }
  end

  test "a third week in a row pays each member a gem" do
    week_at(-7)
    week_at(-14)

    approve(@ada_project)
    approve(@bex_project)

    assert_equal 3, @circuit.reload.current_streak
    gems = LedgerEntry.circuit_streak_bonus.where(source: @week)
    assert_equal [ @ada.id, @bex.id ].sort, gems.pluck(:user_id).sort
    assert_equal [ 1, 1 ], gems.pluck(:gems)
    assert_match(/gem/, @bex.notifications.circuit.last.body)
    get circuit_path
    File.write(Rails.root.join("tmp/screenshots/circuit_streak_gem.html"), response.body)
  end

  test "a streak that isn't a multiple of three pays no gem" do
    week_at(-7)
    week_at(-14)
    week_at(-21)

    approve(@ada_project)
    approve(@bex_project)

    assert_equal 4, @circuit.reload.current_streak
    assert_equal 0, LedgerEntry.circuit_streak_bonus.count
  end

  test "the sixth week pays a second gem when the third already paid one" do
    (1..5).each { week_at(-7 * it) }
    streak_gem(@circuit.weeks.find_by(starts_on: @week.starts_on - 21))

    approve(@ada_project)
    approve(@bex_project)

    assert_equal 6, @circuit.reload.current_streak
    assert_equal 2, LedgerEntry.circuit_streak_bonus.where(source: @week).count
  end

  test "a week completing after a later missed week pays no gem" do
    week_at(-7)
    week_at(-14)
    week_at(7, status: :missed)

    approve(@ada_project)
    approve(@bex_project)

    assert @week.reload.completed?
    assert_equal 0, @circuit.reload.current_streak
    assert_equal 0, LedgerEntry.circuit_streak_bonus.count
  end

  test "a week completing late outside the current run pays no gem for that run" do
    week_at(7, status: :missed)
    [ 14, 21, 28 ].each { week_at(it) }

    travel_to(4.weeks.from_now) do
      approve(@ada_project)
      approve(@bex_project)

      assert @week.reload.completed?
      assert_equal 3, @circuit.reload.current_streak
      assert_equal 0, LedgerEntry.circuit_streak_bonus.where(source: @week).count
    end
  end

  test "a revert takes back that member's gem and the teammate keeps theirs" do
    week_at(-7)
    week_at(-14)
    approve(@ada_project)
    approve(@bex_project)

    @ada_project.reload.revert!(actor: create_user(admin: true), reason: "The hours were not theirs.")

    assert_equal(-1, LedgerEntry.circuit_streak_bonus_reversed.where(user: @ada, source: @week).sum(:gems))
    assert_equal 0, LedgerEntry.circuit_streak_bonus_reversed.where(user: @bex).count
  end

  test "a member who aged out gets no streak gem" do
    week_at(-7)
    week_at(-14)
    @bex.update_columns(aged_out: true)

    approve(@ada_project)
    approve(@bex_project)

    assert_equal [ @ada.id ], LedgerEntry.circuit_streak_bonus.where(source: @week).pluck(:user_id)
  end

  test "a week that started after the round ended never settles, one that started before still does" do
    Setting.current.update!(program_ends_on: @week.starts_on - 1)
    approve(@ada_project)
    approve(@bex_project)

    assert @week.reload.pending?
    assert_equal 0, LedgerEntry.circuit_completed.count

    Setting.current.update!(program_ends_on: Date.yesterday)
    assert Circuit.round_over?
    Circuits::Settle.call(@week)

    assert @week.reload.completed?
    assert_equal [ 3, 3 ], LedgerEntry.circuit_completed.where(source: @week).pluck(:coins)
  end
end
