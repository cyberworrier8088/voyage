# frozen_string_literal: true

require "test_helper"

class DevlogTest < ActiveSupport::TestCase
  setup do
    @project = create_project(hackatime_names: %w[thing])
    @user = @project.user
    @reviewer = create_reviewer
  end

  # Tracked seconds live on the links, and every test here is really about how
  # much time the gate thinks has passed.
  def log_seconds(total)
    @project.hackatime_links.first.update!(counted_seconds: total)
    @user.reload
  end

  def write_devlog(body: "Wired the ledger up to the coins page and fixed the off-by-one.")
    Devlog.create(project: @project, body: body)
  end

  # --- The gate ------------------------------------------------------------

  test "nobody can write a devlog before the interval has passed" do
    log_seconds(3.hours.to_i)
    devlog = write_devlog

    assert_not devlog.persisted?
    assert_match(/opens after about 4 more hours/, devlog.errors.full_messages.join)
  end

  test "the interval opens the slot" do
    log_seconds(7.hours.to_i)

    assert Devlog.eligible?(@user)
    assert write_devlog.persisted?
  end

  test "the next slot is measured from the last devlog, not from zero" do
    log_seconds(7.hours.to_i)
    write_devlog

    assert_not Devlog.eligible?(@user), "seven hours bought one slot, not two"
    assert_equal 7.hours.to_i, Devlog.seconds_remaining(@user)

    log_seconds(14.hours.to_i)

    assert Devlog.eligible?(@user)
  end

  # A rate limit, not a rate. This is the line that keeps hours out of the
  # scoring: more of them never buys more, only sooner.
  test "more hours never mean more coins" do
    log_seconds(70.hours.to_i)
    devlog = write_devlog
    devlog.approve!(reviewer: @reviewer)

    assert_equal LedgerEntry::COIN_VALUES["devlogged"], LedgerEntry.find_by(source: devlog).coins
  end

  test "the interval is a setting and not a constant" do
    Setting.current.update!(devlog_interval_seconds: 1.hour.to_i)
    log_seconds(1.hour.to_i)

    assert write_devlog.persisted?
  end

  test "a devlog belongs to its writer's own submission" do
    devlog = Devlog.new(project: @project, user: create_user, body: "Trying to log on somebody else's work here.")

    assert_not devlog.valid?
    assert_match(/your own submission/, devlog.errors.full_messages.join)
  end

  test "a devlog has to say something" do
    log_seconds(7.hours.to_i)

    assert_not Devlog.create(project: @project, body: "did stuff").persisted?
  end

  # --- The lane ------------------------------------------------------------

  test "a devlog pays on approval and never on submission" do
    log_seconds(7.hours.to_i)
    devlog = write_devlog

    before = @user.coins

    assert devlog.pending?
    assert_equal before, @user.reload.coins, "nothing is paid while it waits"
    assert_equal LedgerEntry::COIN_VALUES["devlogged"], devlog.pending_coins

    devlog.approve!(reviewer: @reviewer, note: "Real work.")

    assert devlog.reload.approved?
    assert_equal @reviewer, devlog.reviewer
    assert_equal before + LedgerEntry::COIN_VALUES["devlogged"], @user.reload.coins
  end

  test "a rejected devlog pays nothing and takes nothing back" do
    log_seconds(7.hours.to_i)
    devlog = write_devlog
    before = @user.coins

    assert devlog.reject!(reviewer: @reviewer, note: "This is the submission, not a devlog.")
    assert_equal before, @user.reload.coins
    assert_not LedgerEntry.exists?(kind: :devlogged)
  end

  test "a devlog cannot be decided twice" do
    log_seconds(7.hours.to_i)
    devlog = write_devlog
    devlog.approve!(reviewer: @reviewer)

    assert_not devlog.reject!(reviewer: @reviewer, note: "Changed my mind.")
    assert devlog.reload.approved?
    assert_equal 1, LedgerEntry.where(kind: :devlogged).count
  end

  test "an approved devlog lands in the submission's trail" do
    log_seconds(7.hours.to_i)
    devlog = write_devlog
    devlog.approve!(reviewer: @reviewer)

    event = @project.events.last

    assert event.devlogged?
    assert event.shared?, "the writer has to be able to see it"
  end

  test "the lane is oldest first" do
    log_seconds(7.hours.to_i)
    first = write_devlog
    log_seconds(14.hours.to_i)
    second = write_devlog
    second.approve!(reviewer: @reviewer)

    assert_equal [ first ], Devlog.awaiting_review.to_a
  end
end
