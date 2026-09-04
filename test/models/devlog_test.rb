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
    @project.reload
    @user.reload
  end

  def write_devlog(body: "Wired the ledger up to the coins page and fixed the off-by-one.")
    Devlog.create(project: @project, body: body)
  end

  # The submission's own verdict, which is what pays every devlog under it.
  def approve_the_project
    @project.update!(status: :submitted, shipped_at: Time.current)
    @project.approve!(reviewer: @reviewer, message: "Good work.", justification: "It is real.")
    @project.reload
  end

  # --- The gate ------------------------------------------------------------

  test "the first devlog waits for three hours on the submission" do
    log_seconds(1.hour.to_i)
    devlog = write_devlog

    assert_not devlog.persisted?
    assert_match(/first devlog opens once this submission has 3 hours/,
                 devlog.errors.full_messages.join)
  end

  test "nobody can write a devlog before the interval has passed" do
    log_seconds(3.hours.to_i)
    devlog = write_devlog

    assert_not devlog.persisted?
    assert_match(/opens after another 5 hours/, devlog.errors.full_messages.join)
  end

  test "the interval opens the slot" do
    log_seconds(8.hours.to_i)

    assert Devlog.open_for?(@project)
    assert write_devlog.persisted?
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

  # A rate limit, not a rate. This is the line that keeps hours out of the
  # scoring: more of them never buys more, only sooner.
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

  test "a devlog belongs to its writer's own submission" do
    devlog = Devlog.new(project: @project, user: create_user, body: "Trying to log on somebody else's work here.")

    assert_not devlog.valid?
    assert_match(/your own submission/, devlog.errors.full_messages.join)
  end

  test "a devlog has to say something" do
    log_seconds(8.hours.to_i)

    assert_not Devlog.create(project: @project, body: "did stuff").persisted?
  end

  # --- The lane ------------------------------------------------------------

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

  # The other order: a reviewer working through a leftover after the submission
  # has already been paid out. There is no later moment, so this one is it.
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

  test "a devlog cannot be decided twice" do
    log_seconds(8.hours.to_i)
    devlog = write_devlog
    devlog.approve!(reviewer: @reviewer)

    assert_not devlog.reject!(reviewer: @reviewer, note: "Changed my mind.")
    assert devlog.reload.approved?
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

  test "a devlog lands in the submission's trail when it is written" do
    log_seconds(8.hours.to_i)
    write_devlog

    event = @project.events.last

    assert event.devlogged?
    assert event.shared?, "the writer has to be able to see it"
    assert_equal @user, event.actor
  end

  # Anchored on the verdict and not on the ship: a devlog written before a
  # reship is still work nobody has answered for.
  test "the round under review is everything written since the last verdict" do
    log_seconds(8.hours.to_i)
    answered = write_devlog
    answered.approve!(reviewer: @reviewer)
    @project.update!(status: :submitted, shipped_at: Time.current)
    @project.reject!(reviewer: @reviewer, reason: "Not yet.")
    log_seconds(16.hours.to_i)
    fresh = write_devlog

    assert_equal [ fresh ], @project.devlogs_this_round.to_a
    assert_equal [ fresh ], @project.devlogs_awaiting_review.to_a
  end

  test "the lane is oldest first" do
    log_seconds(8.hours.to_i)
    first = write_devlog
    log_seconds(16.hours.to_i)
    second = write_devlog
    second.approve!(reviewer: @reviewer)

    assert_equal [ first ], Devlog.awaiting_review.to_a
  end

  # --- What comes with the words -------------------------------------------

  def upload(name, type) = Rack::Test::UploadedFile.new(file_fixture(name), type)

  test "an image or a video can come with it" do
    log_seconds(8.hours.to_i)
    devlog = Devlog.new(project: @project, body: "A" * 60)
    devlog.media.attach(upload("clip.mp4", "video/mp4"))

    assert devlog.save
    assert devlog.reload.media_video?
  end

  test "anything that is not an image or a video is refused" do
    log_seconds(8.hours.to_i)
    devlog = Devlog.new(project: @project, body: "A" * 60)
    devlog.media.attach(upload("not_an_image.txt", "text/plain"))

    assert_not devlog.valid?
    assert_match(/image .* or a video/, devlog.errors[:media].first)
  end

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
