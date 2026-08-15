# frozen_string_literal: true

require "test_helper"

# The four things Phase 5 hung on the map: the sealed rail keys, the charter
# board, the horizon and the one act to do next.
#
# The through-line in all of them is that the map has to be worth arriving at
# on day nine, and that none of it is allowed to lie. So most of what is
# asserted here is what the app *does not* say: no deadline until somebody sets
# one, no fabricated activity, no promise about what any of it is worth.
class CharterTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(name: "Cornifer")
    sign_in_as(@user)
  end

  # --- The rail's seals ---------------------------------------------------

  # A newcomer has shipped nothing, so two of the three side rooms have nothing
  # in them. They are still drawn, in the same place and at the same size: a
  # rail that grows a key later teaches the corner twice, and a room you cannot
  # see is a room nobody works towards.
  test "a sealed key is drawn, is not a link, and says what opens it" do
    get overview_path

    assert_select ".rail__key--sealed", 2
    assert_select ".rail a[href=?]", inventory_path, count: 0
    assert_select ".rail a[href=?]", leaderboard_path, count: 0

    assert_select ".rail__key--sealed", text: /Inventory/ do
      assert_select ".rail__seal", text: "Ship something first"
    end
    assert_select ".rail__key--sealed", text: /Leaderboard/ do
      assert_select ".rail__seal", text: "Get one approved"
    end
  end

  # The act is real text in the key and it is also the accessible name, for the
  # same reason the caption is on an open key: a condition that only shows up
  # under a pointer is a condition a phone never gets.
  test "the act that opens a key is announced, not only shown" do
    get overview_path

    assert_select ".rail__key--sealed[aria-label=?]", "Inventory. Ship something first"
  end

  # Submissions is the room where the acts that open the others happen, and
  # Coins is the sheet somebody has just finished building. Sealing either
  # would be sealing a door with something behind it.
  test "submissions and coins are never sealed" do
    get overview_path

    assert_select ".rail nav a[href=?]", projects_path
    assert_select ".rail nav a[href=?]", coins_path
  end

  test "shipping opens the key it said it would" do
    get overview_path
    assert_select ".rail a[href=?]", inventory_path, count: 0

    Award.grant!(user: @user, kind: :shipped)
    get overview_path

    assert_select ".rail a[href=?]", inventory_path
    assert_select ".rail__key--sealed", text: /Inventory/, count: 0
  end

  # The seal is a mark on a checklist, not a lock on a door. Progression is
  # never allowed to gate functionality, so the route stays open and somebody
  # who types the address gets the page.
  test "a sealed key does not gate the page behind it" do
    get inventory_path

    assert_response :success
  end

  # --- The charter board --------------------------------------------------

  test "the board offers a handful of acts, each with what it pays" do
    get overview_path

    assert_select ".charter"
    assert_select ".charter__task", Charter::ON_THE_BOARD
    # A meter per task, drawn server-side with its real value, so the bar is
    # right before any JavaScript runs.
    assert_select ".charter__task [role=meter]", Charter::ON_THE_BOARD
  end

  # The quest Aldren hands over by name at the end of the way in. It has to be
  # on the board when they arrive, first, lit, and a real link: the last step of
  # the walkthrough points at it and will not let go until it is pressed.
  test "somebody with nothing built is handed the first project, lit and first" do
    get overview_path

    assert_select ".charter__task--lit", 1
    assert_select ".charter__list li:first-child .charter__task--lit[href=?]", new_project_path do
      assert_select ".charter__name", text: "Make your first project"
    end
  end

  test "the first project leaves the board once there is one" do
    create_project(user: @user)

    get overview_path

    assert_select ".charter__task--lit", count: 0
    assert_select ".charter__name", text: "Make your first project", count: 0
  end

  # Deterministic from the week and the account. Two loads in the same session
  # must not reshuffle the board under somebody halfway through one of them.
  test "the same week gives the same board" do
    get overview_path
    first = css_select(".charter__name").map(&:text)

    get overview_path

    assert_equal first, css_select(".charter__name").map(&:text)
    assert_equal Charter::ON_THE_BOARD, first.length
  end

  test "a task counts real acts and marks itself done" do
    board = Charter.board(@user)
    ship = board.find { |task| task.key == "ship_one" } ||
           Charter::Standing.new(Charter.find("ship_one"), @user)

    assert_equal 0, ship.done
    assert_not ship.complete?

    Award.grant!(user: @user, kind: :shipped)

    assert Charter::Standing.new(Charter.find("ship_one"), @user).complete?
  end

  # A task asking for three of something does not get more finished when you
  # have done five, and a bar past its own end reads as a bug.
  test "progress is capped at what the task asked for" do
    3.times { |i| Award.grant!(user: @user, kind: :shipped, source: create_project(user: @user)) }

    standing = Charter::Standing.new(Charter.find("ship_one"), @user)

    assert_equal 3, standing.done
    assert_equal 1, standing.counted
  end

  # Coins are a number this app has already decided and can honour. What they
  # are eventually worth has not been decided, so nothing on the board may
  # imply it.
  test "the board never says what the coins are for" do
    get overview_path

    assert_select ".charter" do |charter|
      text = charter.first.text
      %w[prize reward shop buy spend redeem].each do |word|
        assert_no_match(/#{word}/i, text, "the charter board implied a reward with #{word.inspect}")
      end
    end
  end

  # --- The horizon --------------------------------------------------------

  # The state the app actually ships in, and therefore the one written first.
  # Nobody has decided when a round closes, so no surface announces one.
  test "no end date means no horizon at all" do
    assert_nil Setting.current.program_ends_on

    get overview_path

    assert_select ".horizon", count: 0
  end

  test "an end date renders as remaining time and the date itself" do
    Setting.current.update!(program_ends_on: @user.today + 21)

    get overview_path

    assert_select ".horizon__readout", text: /3 weeks left/
    assert_select ".horizon__date", text: /The round closes/
  end

  # Days rather than weeks once the number is small enough that a week is a
  # useless unit, and warm rather than calm once it is nearly over.
  test "the last few days are counted in days and said in a warmer tone" do
    Setting.current.update!(program_ends_on: @user.today + 2)

    get overview_path

    assert_select ".horizon--close .horizon__readout", text: /2 days left/
  end

  # "0 days left" on a round that closed last month is worse than silence, and
  # what happens after a round closes has not been decided either.
  test "a date that has passed says nothing rather than zero" do
    Setting.current.update!(program_ends_on: @user.today - 1)

    get overview_path

    assert_select ".horizon", count: 0
  end

  # The boundary is the participant's own day, not the server's. Two people
  # looking at the same round from different timezones should not disagree
  # about how much of it is left by a day.
  test "the horizon counts from the participant's own day" do
    @user.update!(time_zone: "Pacific/Auckland")
    Setting.current.update!(program_ends_on: @user.today + 5)

    get overview_path

    assert_select ".horizon__readout", text: /5 days left/
  end

  # --- Do this next -------------------------------------------------------

  test "a participant with nothing on the books is pointed at starting one" do
    get overview_path

    assert_select ".next-step a[href=?]", new_project_path
    assert_select ".next-step__body", text: /Nothing on the books yet/
  end

  # The state most likely to end somebody's participation, so it wins over
  # every other suggestion the map could make.
  test "work that came back outranks everything else on offer" do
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

  # Everything is with the reviewers. There is genuinely nothing to do on any
  # of them, and the honest answer is still a thing to press.
  test "waiting on reviewers says so and still offers something to do" do
    create_shipped_project(user: @user)

    get overview_path

    assert_select ".next-step__body", text: /with the reviewers/
    assert_select ".next-step a[href=?]", new_project_path
  end

  # A locked round is the one case where every button would refuse. Pointing
  # at one anyway is worse than saying so.
  test "a locked round is said plainly rather than pointed at a refusal" do
    Setting.lock!("The gates are shut until the next round.")

    get overview_path

    assert_select ".next-step__body", text: /gates are shut/
    assert_select ".next-step a[href=?]", new_project_path, count: 0
  end

  # There is always exactly one. Three suggestions of equal weight is a
  # decision to make rather than a thing to do.
  test "there is one act on offer and never a menu of them" do
    create_shipped_project(user: @user)
    create_project(user: @user)

    get overview_path

    assert_select ".next-step", 1
    assert_select ".next-step a", 1
  end

  # --- The hall -----------------------------------------------------------

  # The one component with a real temptation attached. An empty program has no
  # activity, and the answer is to say so, not to seed some.
  test "an empty program says the hall is quiet rather than inventing anybody" do
    get overview_path

    assert_select ".hall__empty", text: /Quiet so far/
    assert_select ".hall__entry", count: 0
  end

  test "the hall shows real acts by real people once there are some" do
    other = create_user(name: "Iselda")
    Award.grant!(user: other, kind: :shipped)

    get overview_path

    assert_select ".hall__entry" do
      assert_select ".hall__who", text: "Iselda"
      assert_select ".hall__what", text: "handed something in"
    end
    assert_select ".hall__empty", count: 0
  end

  # An admin's decision is between them and the person they gave it to. On a
  # public feed it invites everybody else to work out why they did not get one.
  test "admin grants stay off the hall" do
    other = create_user(name: "Iselda")
    Award.grant!(user: other, kind: :granted, coins: 50, actor: create_user(admin: true),
                 reason: "Ran the workshop.")

    get overview_path

    assert_select ".hall__entry", count: 0
    assert_select ".hall__empty"
  end

  # What somebody earned is on their own sheet. The hall is about what
  # happened, and a feed of amounts is a leaderboard nobody agreed to.
  test "the hall reports acts without reporting amounts" do
    other = create_user(name: "Iselda")
    Award.grant!(user: other, kind: :approved)

    get overview_path

    assert_select ".hall" do |hall|
      assert_no_match(/\d+\s*coins/i, hall.first.text)
      assert_no_match(/◈/, hall.first.text)
    end
  end
end
