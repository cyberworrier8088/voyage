# frozen_string_literal: true

# The standing acts on the board, what each one pays, and how far along a
# participant is on it.
#
# Same shape as Badges: one list in one file, because the board that draws a
# task, the bar that fills on it and the sentence under it all have to agree.
# `line` is the words on the card and `progress` is the code that counts, and
# they sit on adjacent lines so drift is visible rather than discoverable.
#
# Everything in here counts *acts*, never durations. A task worth doing for
# fifteen minutes and a task worth doing for ten hours would put the seconds
# back in the middle of the progression layer, which is the one thing the
# ledger is built to keep out.
module Charter
  # key      what the rotation and the seen-set address it by
  # name     the card's heading
  # line     one sentence, the whole explanation
  # glyph    the mark on the card
  # coins    what finishing it is worth, for the "pays N" line
  # target   how many of the thing
  # done     takes a user, returns how many they have so far
  # route    the name of a route helper, when the card is a door rather than a
  #          description. Most are descriptions: "ship three submissions" has
  #          no one page to send anybody to.
  Task = Data.define(:key, :name, :line, :glyph, :coins, :target, :done, :route) do
    def initialize(route: nil, **) = super

    def door? = route.present?
  end

  CATALOGUE = [
    Task.new(
      key: "ship_one", name: "Hand something in",
      line: "Ship a project so a reviewer can look at it.",
      glyph: "⚑", coins: Award::ACTS.fetch("shipped"), target: 1,
      done: ->(user) { Award.where(user: user, kind: :shipped).count }
    ),
    Task.new(
      key: "devlog_one", name: "Write a devlog",
      line: "Post one devlog and get it counted.",
      glyph: "✎", coins: Award::ACTS.fetch("devlogged"), target: 1,
      done: ->(user) { Award.where(user: user, kind: :devlogged).count }
    ),
    Task.new(
      key: "answer_two", name: "Reply to a reviewer",
      line: "Answer a reviewer on two of your projects.",
      glyph: "✉", coins: Award::ACTS.fetch("answered") * 2, target: 2,
      done: ->(user) { Award.where(user: user, kind: :answered).count }
    ),
    Task.new(
      key: "draft_two", name: "Start a second project",
      line: "Have two projects on the go at once.",
      glyph: "☰", coins: Award::ACTS.fetch("drafted"), target: 2,
      done: ->(user) { user.projects.count }
    ),
    Task.new(
      key: "ship_three", name: "Ship three projects",
      line: "Ship three of them before the round closes.",
      glyph: "⚔", coins: Award::ACTS.fetch("shipped") * 3, target: 3,
      done: ->(user) { Award.where(user: user, kind: :shipped).count }
    ),
    Task.new(
      key: "revise_one", name: "Fix one and send it back",
      line: "Rework a project that was sent back, then ship it again.",
      glyph: "⟲", coins: Award::ACTS.fetch("revised"), target: 1,
      done: ->(user) { Award.where(user: user, kind: :revised).count }
    )
  ].freeze

  # The one task that is not on the rotation, because it only happens once and
  # waiting a week for it to come round would be absurd. Aldren hands this out
  # by name at the end of the way in, so it is on the board when they arrive,
  # at the top, lit, and it is the only card that is a door: the tour ends by
  # pointing at it and walking them through opening it.
  #
  # It leaves the board the moment there is a project, finished or not. A
  # first project is done when it exists; the rest of what to do with it is
  # what the other cards are for.
  FIRST_PROJECT = Task.new(
    key: "first_project", name: "Make your first project",
    line: "Start it with a name and a sentence. Everything else can come later.",
    glyph: "✦", coins: Award::ACTS.fetch("drafted"), target: 1,
    done: ->(user) { user.projects.count }, route: :new_project_path
  )

  # The other one-off, and the other card that is on the board before anybody
  # has done anything. It is ticked by the last step of the walkthrough, which
  # is the only thing that writes a `toured` award, so it cannot be finished by
  # accident and it cannot be finished twice.
  COMPLETE_TUTORIAL = Task.new(
    key: "complete_tutorial", name: "Complete the tutorial",
    line: "Let Aldren walk you round the app. It takes a minute, and it pays.",
    glyph: "◈", coins: Award::ACTS.fetch("toured"), target: 1,
    done: ->(user) { Award.where(user: user, kind: :toured).count }
  )

  BY_KEY = CATALOGUE.index_by(&:key)
                    .merge(FIRST_PROJECT.key => FIRST_PROJECT,
                           COMPLETE_TUTORIAL.key => COMPLETE_TUTORIAL).freeze

  # How many are on the board at once. Two or three: a board of six is a list,
  # and a list is something to read rather than something to do.
  ON_THE_BOARD = 3

  # How often the board turns over. A week, so that a task nobody got round to
  # on Tuesday is still there on Thursday, and so that the board is a thing
  # that changes rather than a thing that is different every time you look.
  CADENCE_DAYS = 7

  # What a participant is being asked to do today.
  #
  # Deterministic from the date and the account, not random and not stored:
  # two renders in the same week give the same three tasks, so the board does
  # not reshuffle under somebody halfway through one, and there is no column to
  # migrate when the catalogue changes. Seeded per user as well as per week, so
  # the whole program is not staring at an identical board.
  def self.board(user, on: nil)
    on ||= user.today
    tasks = rotation(user, on)
    # In front of the rotation rather than among it: somebody with nothing
    # started has one thing to do, and it is this. The board stays the same
    # height, so the newest arrival reads two standing acts rather than three.
    #
    # It also stays for the length of the walkthrough, ticked, because the walk
    # round the map opens by pointing at it: a quest that vanished the moment
    # it was finished would be a quest nobody ever saw themselves finish.
    tasks = [ COMPLETE_TUTORIAL, *tasks ] if pin_tutorial?(user)
    tasks = [ FIRST_PROJECT, *tasks ] if pin_first_project?(user)
    tasks = tasks.first(ON_THE_BOARD)

    tasks.map { |task| Standing.new(task, user) }
  end

  def self.find(key) = BY_KEY[key.to_s]

  # Until it is done, and then until the walkthrough that celebrates it is
  # over. `tour_seen_at` is set by the last card of that walk or by skipping
  # it, so this is a state somebody leaves once and never returns to.
  def self.pin_first_project?(user) = user.projects.none? || user.tour_seen_at.nil?
  private_class_method :pin_first_project?

  # The same, plus the rest of the day it was finished on. The walk marks
  # itself seen without reloading the page, so a card that left the board the
  # instant it was earned would be a quest nobody ever saw themselves finish.
  def self.pin_tutorial?(user)
    user.tour_seen_at.nil? || user.tour_seen_at.to_date == user.today
  end
  private_class_method :pin_tutorial?

  # The window the board belongs to, as an integer. Also what the celebration
  # keys itself on, so finishing a task plays once in the week it was finished
  # rather than on every page load after it.
  def self.period(on) = on.to_date.to_time.to_i / (CADENCE_DAYS * 86_400)

  def self.rotation(user, on)
    seed = period(on) + user.id.to_i
    CATALOGUE.rotate(seed % CATALOGUE.length).first(ON_THE_BOARD)
  end
  private_class_method :rotation

  # One task, as it stands for one participant. Reads the ledger once at
  # construction, so a card that draws its bar, its count and its state does
  # not ask three times.
  class Standing
    attr_reader :task, :done

    def initialize(task, user)
      @task = task
      @done = task.done.call(user).to_i
    end

    def key = task.key
    def name = task.name
    def line = task.line
    def glyph = task.glyph
    def coins = task.coins
    def target = task.target
    def route = task.route
    def door? = task.door?
    def first? = task.key == FIRST_PROJECT.key
    def tutorial? = task.key == COMPLETE_TUTORIAL.key

    # Capped, because a task asking for three ships does not get more finished
    # when you have shipped five, and a bar past its own end reads as a bug.
    def counted = done.clamp(0, target)

    def complete? = done >= target

    def remaining = [ target - done, 0 ].max
  end
end
