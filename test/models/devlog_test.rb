# frozen_string_literal: true

require "test_helper"

class DevlogTest < ActiveSupport::TestCase
  setup do
    @project = create_project(hackatime_names: %w[thing])
    @user = @project.user
    @reviewer = create_reviewer
  end

  def log_seconds(total)
    @project.hackatime_links.first.update!(counted_seconds: total)
    @project.reload
    @user.reload
  end

  def write_devlog(body: "Wired the ledger up to the coins page and fixed the off-by-one.")
    Devlog.create(project: @project, body: body)
  end

  def approve_the_project
    @project.update!(status: :submitted, shipped_at: Time.current)
    @project.approve!(reviewer: @reviewer, message: "Good work.", justification: "It is real.")
    @project.reload
  end

  test "the next slot is measured from the last devlog, not from zero" do
    log_seconds(8.hours.to_i)
    write_devlog

    assert_not Devlog.open_for?(@project), "eight hours bought one slot, not two"
    assert_equal 8.hours.to_i, Devlog.seconds_remaining(@user)

    log_seconds(16.hours.to_i)

    assert Devlog.open_for?(@project)
  end

  test "an approved submission has nothing left to devlog" do
    log_seconds(20.hours.to_i)
    approve_the_project

    assert_match(/closed/, Devlog.gate(@project))
    assert_not write_devlog.persisted?
  end

  test "more hours never mean more coins" do
    log_seconds(70.hours.to_i)
    devlog = write_devlog
    devlog.approve!(reviewer: @reviewer)
    approve_the_project

    assert_equal LedgerEntry::COIN_VALUES["devlogged"], LedgerEntry.find_by(source: devlog).coins
  end

  test "the interval is a setting and not a constant" do
    Setting.current.update!(devlog_interval_seconds: 1.hour.to_i)
    log_seconds(3.hours.to_i)

    assert write_devlog.persisted?
  end

  test "an approved devlog is paid when the submission is approved, not before" do
    log_seconds(8.hours.to_i)
    devlog = write_devlog
    before = @user.coins

    assert devlog.pending?
    assert_equal LedgerEntry::COIN_VALUES["devlogged"], devlog.pending_coins

    devlog.approve!(reviewer: @reviewer, note: "Real work.")

    assert devlog.reload.approved?
    assert_equal @reviewer, devlog.reviewer
    assert_not devlog.paid?, "the submission has not been approved yet"
    assert_equal before, @user.reload.coins

    approve_the_project

    assert devlog.reload.paid?
    assert_equal before + LedgerEntry::COIN_VALUES["devlogged"] +
                 LedgerEntry::COIN_VALUES["approved"], @user.reload.coins
  end

  test "a devlog approved after the submission was paid is paid on the spot" do
    log_seconds(8.hours.to_i)
    devlog = write_devlog
    approve_the_project
    before = @user.reload.coins

    devlog.approve!(reviewer: @reviewer)

    assert devlog.reload.paid?
    assert_equal before + LedgerEntry::COIN_VALUES["devlogged"], @user.reload.coins
  end

  test "a rejected devlog pays nothing, even once the submission is approved" do
    log_seconds(8.hours.to_i)
    devlog = write_devlog
    before = @user.coins

    assert devlog.reject!(reviewer: @reviewer, note: "This is the submission, not a devlog.")
    approve_the_project

    assert_equal before + LedgerEntry::COIN_VALUES["approved"], @user.reload.coins
    assert_not LedgerEntry.exists?(kind: :devlogged)
  end

  test "a devlog is paid once however many times the release runs" do
    log_seconds(8.hours.to_i)
    devlog = write_devlog
    devlog.approve!(reviewer: @reviewer)
    approve_the_project

    @project.send(:grant_release!)
    devlog.pay!

    assert_equal 1, LedgerEntry.where(kind: :devlogged).count
  end

  test "a clawed-back devlog payout can be paid again" do
    log_seconds(8.hours.to_i)
    devlog = write_devlog
    devlog.approve!(reviewer: @reviewer)
    approve_the_project
    entry = LedgerEntry.find_by(kind: :devlogged, source: devlog)

    LedgerEntry.reverse!(entry, actor: create_user(admin: true))

    assert_not devlog.reload.paid?
    assert_not_includes Devlog.paid_ids([ devlog.id ]), devlog.id

    devlog.pay!

    assert devlog.reload.paid?
    assert_includes Devlog.paid_ids([ devlog.id ]), devlog.id
  end

  def upload(name, type) = Rack::Test::UploadedFile.new(file_fixture(name), type)

  test "a file over fifty megabytes is refused" do
    log_seconds(8.hours.to_i)
    devlog = Devlog.new(project: @project, body: "A" * 60)
    devlog.media.attach(upload("screenshot.png", "image/png"))
    devlog.media.blob.byte_size = Devlog::MEDIA_MAX_BYTES + 1

    assert_not devlog.valid?
    assert_match(/smaller than 50MB/, devlog.errors[:media].first)
  end

  test "a link has to be one http URL" do
    log_seconds(8.hours.to_i)

    assert Devlog.new(project: @project, body: "A" * 60, link: "https://a.example/x").valid?
    assert_not Devlog.new(project: @project, body: "A" * 60,
                          link: "https://ok.example\njavascript:alert(1)").valid?
    assert_not Devlog.new(project: @project, body: "A" * 60, link: "alert(1)").valid?
  end
end
