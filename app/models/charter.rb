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
  Task = Data.define(:key, :name, :line, :glyph, :coins, :target, :done)

  CATALOGUE = [
    Task.new(
      key: "ship_one", name: "Hand something in",
      line: "Ship a submission and put it in front of a reviewer.",
      glyph: "⚑", coins: Award::ACTS.fetch("shipped").first, target: 1,
      done: ->(user) { Award.where(user: user, kind: :shipped).count }
    ),
    Task.new(
      key: "devlog_one", name: "Write it down",
      line: "Get one devlog checked and counted.",
      glyph: "✎", coins: Award::ACTS.fetch("devlogged").first, target: 1,
      done: ->(user) { Award.where(user: user, kind: :devlogged).count }
    ),
    Task.new(
      key: "answer_two", name: "Answer the court",
      line: "Reply to a reviewer on two of your submissions.",
      glyph: "✉", coins: Award::ACTS.fetch("answered").first * 2, target: 2,
      done: ->(user) { Award.where(user: user, kind: :answered).count }
    ),
    Task.new(
      key: "draft_two", name: "Keep a second iron in",
      line: "Have two submissions started at once.",
      glyph: "☰", coins: Award::ACTS.fetch("drafted").first, target: 2,
      done: ->(user) { user.projects.count }
    ),
    Task.new(
      key: "ship_three", name: "Three in the round",
      line: "Ship three submissions before the round closes.",
      glyph: "⚔", coins: Award::ACTS.fetch("shipped").first * 3, target: 3,
      done: ->(user) { Award.where(user: user, kind: :shipped).count }
    ),
    Task.new(
      key: "revise_one", name: "Take it back up",
      line: "Rework a submission that was sent back, and ship it again.",
      glyph: "⟲", coins: Award::ACTS.fetch("revised").first, target: 1,
      done: ->(user) { Award.where(user: user, kind: :revised).count }
    )
  ].freeze

  BY_KEY = CATALOGUE.index_by(&:key).freeze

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
    rotation(user, on).map { |task| Standing.new(task, user) }
  end

  def self.find(key) = BY_KEY[key.to_s]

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

    # Capped, because a task asking for three ships does not get more finished
    # when you have shipped five, and a bar past its own end reads as a bug.
    def counted = done.clamp(0, target)

    def complete? = done >= target

    def remaining = [ target - done, 0 ].max
  end
end
