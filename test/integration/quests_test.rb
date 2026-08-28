# frozen_string_literal: true

require "test_helper"

# Covers the locked sidebar links, quests board, end date, and next-step
# suggestion. Many assertions check what the app does NOT say (no deadline
# until set, no fabricated activity, no promised reward value).
class QuestsTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(name: "Cornifer")
    sign_in_as(@user)
  end

  # --- The sidebar's locks ---------------------------------------------------

  # Locked links stay in place (same size/position) rather than appearing later.
  test "a locked link is drawn, is not a link, and says what opens it" do
    get overview_path

    assert_select ".sidebar__link--locked", 1
    assert_select ".sidebar a[href=?]", leaderboard_path, count: 0

    assert_select ".sidebar__link--locked", text: /Leaderboard/ do
      assert_select ".sidebar__lock", text: "Get one approved"
    end
  end

  test "inventory is never locked" do
    get overview_path

    assert_select ".sidebar a[href=?]", inventory_path
    assert_select ".sidebar__link--locked", text: /Inventory/, count: 0
  end

  test "the act that opens a link is announced, not only shown" do
    get overview_path

    assert_select ".sidebar__link--locked[aria-label=?]", "Leaderboard. Get one approved"
  end

  test "submissions is never locked" do
    get overview_path

    assert_select ".sidebar nav a[href=?]", projects_path
  end

  test "an approval opens the link it said it would" do
    get overview_path
    assert_select ".sidebar a[href=?]", leaderboard_path, count: 0

    LedgerEntry.grant!(user: @user, kind: :approved)
    get overview_path

    assert_select ".sidebar a[href=?]", leaderboard_path
    assert_select ".sidebar__link--locked", text: /Leaderboard/, count: 0
  end

  # Progression must never gate functionality: the route stays open even when the sidebar link is locked.
  test "a locked link does not gate the page behind it" do
    get leaderboard_path

    assert_response :success
  end

  # --- The quests board --------------------------------------------------

  test "the board offers a handful of acts, each with what it pays" do
    get overview_path

    assert_select ".quests"
    assert_select ".quests__task", Quests::ON_THE_BOARD
    # Meters render server-side with real values, not just via JS.
    assert_select ".quests__task [role=meter]", Quests::ON_THE_BOARD
  end

  test "somebody with nothing built is handed the first project, lit and first" do
    get overview_path

    assert_select ".quests__task--lit", 1
    assert_select ".quests__list li:first-child .quests__task--lit[href=?]", new_project_path do
      assert_select ".quests__name", text: "Make your first project"
    end
  end

  test "the first project leaves the board once there is one" do
    create_project(user: @user)

    get overview_path

    assert_select ".quests__task--lit", count: 0
    assert_select ".quests__name", text: "Make your first project", count: 0
  end

  # Board is deterministic per week+account so it doesn't reshuffle mid-session.
  test "the same week gives the same board" do
    get overview_path
    first = css_select(".quests__name").map(&:text)

    get overview_path

    assert_equal first, css_select(".quests__name").map(&:text)
    assert_equal Quests::ON_THE_BOARD, first.length
  end

  test "a task counts real acts and marks itself done" do
    board = Quests.board(@user)
    ship = board.find { |task| task.key == "ship_one" } ||
           Quests::Standing.new(Quests.find("ship_one"), @user)

    assert_equal 0, ship.done
    assert_not ship.complete?

    LedgerEntry.grant!(user: @user, kind: :shipped)

    assert Quests::Standing.new(Quests.find("ship_one"), @user).complete?
  end

  test "progress is capped at what the task asked for" do
    3.times { |i| LedgerEntry.grant!(user: @user, kind: :shipped, source: create_project(user: @user)) }

    standing = Quests::Standing.new(Quests.find("ship_one"), @user)

    assert_equal 3, standing.done
    assert_equal 1, standing.counted
  end

  test "the board never says what the coins are for" do
    get overview_path

    assert_select ".quests" do |quests|
      text = quests.first.text
      %w[prize reward shop buy spend redeem].each do |word|
        assert_no_match(/#{word}/i, text, "the quests board implied a reward with #{word.inspect}")
      end
    end
  end

  # --- Internal quests -----------------------------------------------------
  # Reported to Airtable only; must never reach a board, card, or coin balance.

  test "an internal quest is never on the board" do
    internal = Quests::INTERNAL.map(&:key)

    assert internal.any?
    assert_empty Quests.board(@user).map(&:key) & internal
  end

  test "an internal quest is never drawn even once it is finished" do
    LedgerEntry.grant!(user: @user, kind: :approved, source: create_project(user: @user))

    get overview_path

    Quests::INTERNAL.each do |task|
      assert_select ".quests__name", text: task.name, count: 0
    end
  end

  test "an internal quest pays nothing of its own" do
    was = @user.coins
    project = create_shipped_project(user: @user)
    project.approve!(reviewer: create_reviewer, message: "Good.", justification: "Fine.")

    expected = was + LedgerEntry::COIN_VALUES.fetch("first_project_created") +
               LedgerEntry::COIN_VALUES.fetch("shipped") + LedgerEntry::COIN_VALUES.fetch("approved")

    assert_equal expected, @user.reload.coins
  end

  test "an internal quest carries no coins to offer" do
    Quests::INTERNAL.each { |task| assert_equal 0, task.coins }
  end

  test "the rotation is drawn from the public catalogue alone" do
    assert_empty Quests::CATALOGUE.select(&:internal?)
  end

  # --- The export ----------------------------------------------------------

  test "every synced quest has a unique Airtable name starting with voyage" do
    names = Quests.synced.map(&:airtable_field)

    assert_equal names.uniq, names
    names.each { |name| assert name.start_with?("voyage"), "#{name} does not start with voyage" }
  end

  test "the export covers the public quests and the internal ones alike" do
    keys = Quests.synced.map(&:key)

    assert_includes keys, "complete_tutorial"
    assert_includes keys, "first_approval"
  end

  test "a quest reports when it was finished and nothing before then" do
    task = Quests.find("ship_one")

    assert_nil Quests.completed_at(@user, task)

    entry = LedgerEntry.grant!(user: @user, kind: :shipped)

    assert_equal entry.created_at, Quests.completed_at(@user, task)
  end

  # A repeat of an already-reported event (e.g. 3rd ship vs. 1st) gets no column.
  test "a quest that repeats an already reported act has no column" do
    keys = Quests.synced.map(&:key)

    assert_not_includes keys, "ship_three"
    assert_not_includes keys, "draft_two"
  end

  test "the export names read as one set" do
    Quests.synced.each do |task|
      assert_match(/\Avoyage[A-Z][A-Za-z]*\z/, task.airtable_field)
    end
  end

  # --- The end date --------------------------------------------------------

  test "no end date means no end date at all" do
    assert_nil Setting.current.program_ends_on

    get overview_path

    assert_select ".end-date", count: 0
  end

  test "an end date renders as remaining time and the date itself" do
    Setting.current.update!(program_ends_on: @user.today + 21)

    get overview_path

    assert_select ".end-date__readout", text: /3 weeks left/
    assert_select ".end-date__date", text: /The round closes/
  end

  test "the last few days are counted in days and said in a warmer tone" do
    Setting.current.update!(program_ends_on: @user.today + 2)

    get overview_path

    assert_select ".end-date--close .end-date__readout", text: /2 days left/
  end

  test "a date that has passed says nothing rather than zero" do
    Setting.current.update!(program_ends_on: @user.today - 1)

    get overview_path

    assert_select ".end-date", count: 0
  end

  # Countdown uses the participant's own timezone, not the server's.
  test "the end date counts from the participant's own day" do
    @user.update!(time_zone: "Pacific/Auckland")
    Setting.current.update!(program_ends_on: @user.today + 5)

    get overview_path

    assert_select ".end-date__readout", text: /5 days left/
  end

  # --- Do this next -------------------------------------------------------

  test "a participant with nothing on the books is pointed at starting one" do
    get overview_path

    assert_select ".next-step a[href=?]", new_project_path
    assert_select ".next-step__body", text: /Nothing started yet/
  end

  test "work that was rejected outranks everything else on offer" do
    project = create_shipped_project(user: @user, title: "Wayward Compass")
    project.reject!(reviewer: create_reviewer, reason: "The demo link 404s.")
    create_project(user: @user, title: "Lumafly Lantern")

    get overview_path

    assert_select ".next-step a[href=?]", project_path(project)
    assert_select ".next-step__body", text: /Wayward Compass/
  end

  test "a draft is pointed at before a new submission is suggested" do
    project = create_project(user: @user, title: "Lumafly Lantern")

    get overview_path

    assert_select ".next-step a[href=?]", project_path(project)
    assert_select ".next-step__body", text: /still a draft/
  end

  test "waiting on reviewers says so and still offers something to do" do
    create_shipped_project(user: @user)

    get overview_path

    assert_select ".next-step__body", text: /with the reviewers/
    assert_select ".next-step a[href=?]", new_project_path
  end

  test "a locked round is said plainly rather than pointed at a refusal" do
    Setting.lock!("The gates are shut until the next round.")

    get overview_path

    assert_select ".next-step__body", text: /gates are shut/
    assert_select ".next-step a[href=?]", new_project_path, count: 0
  end

  test "there is one act on offer and never a menu of them" do
    create_shipped_project(user: @user)
    create_project(user: @user)

    get overview_path

    assert_select ".next-step", 1
    assert_select ".next-step a", 1
  end

  # --- The noticeboard -----------------------------------------------------------

  test "an empty program says the noticeboard is quiet rather than inventing anybody" do
    get overview_path

    assert_select ".noticeboard__empty", text: /Quiet so far/
    assert_select ".noticeboard__entry", count: 0
  end

  test "the noticeboard shows real acts by real people once there are some" do
    other = create_user(name: "Iselda")
    LedgerEntry.grant!(user: other, kind: :shipped)

    get overview_path

    assert_select ".noticeboard__entry" do
      assert_select ".noticeboard__who", text: "Iselda"
      assert_select ".noticeboard__what", text: "shipped something"
    end
    assert_select ".noticeboard__empty", count: 0
  end

  test "admin grants stay off the noticeboard" do
    other = create_user(name: "Iselda")
    LedgerEntry.grant!(user: other, kind: :granted, coins: 50, actor: create_user(admin: true),
                 reason: "Ran the workshop.")

    get overview_path

    assert_select ".noticeboard__entry", count: 0
    assert_select ".noticeboard__empty"
  end

  test "the noticeboard reports acts without reporting amounts" do
    other = create_user(name: "Iselda")
    LedgerEntry.grant!(user: other, kind: :approved)

    get overview_path

    assert_select ".noticeboard" do |board|
      assert_no_match(/\d+\s*coins/i, board.first.text)
      assert_no_match(/◈/, board.first.text)
    end
  end
end
