# frozen_string_literal: true

# The tasks on the board, what each pays, and how far along somebody is.
#
# Everything here counts *acts*, never durations: paying for time would put
# tracked seconds back in the middle of the progression layer.
module Charter
  # `done` takes a user and returns how many they have. `route` is a route
  # helper name, for the few cards that are a door rather than a description.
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

  # Off the rotation: it happens once, so it is pinned rather than waited for.
  FIRST_PROJECT = Task.new(
    key: "first_project", name: "Make your first project",
    line: "Start it with a name and a sentence. Everything else can come later.",
    glyph: "✦", coins: Award::ACTS.fetch("drafted"), target: 1,
    done: ->(user) { user.projects.count }, route: :new_project_path
  )

  # The other one-off. Only the last step of the walkthrough writes a `toured`
  # award, so this cannot be finished by accident or twice.
  COMPLETE_TUTORIAL = Task.new(
    key: "complete_tutorial", name: "Complete the tutorial",
    line: "Let Aldren walk you round the app. It takes a minute, and it pays.",
    glyph: "◈", coins: Award::ACTS.fetch("toured"), target: 1,
    done: ->(user) { Award.where(user: user, kind: :toured).count }
  )

  BY_KEY = CATALOGUE.index_by(&:key)
                    .merge(FIRST_PROJECT.key => FIRST_PROJECT,
                           COMPLETE_TUTORIAL.key => COMPLETE_TUTORIAL).freeze

  ON_THE_BOARD = 3

  CADENCE_DAYS = 7

  # Deterministic from the date and the account, not random and not stored: two
  # renders in the same week give the same tasks, so the board does not
  # reshuffle under somebody halfway through one.
  def self.board(user, on: nil)
    on ||= user.today
    tasks = rotation(user, on)
    # Pinned in front of the rotation, and held there through the walkthrough:
    # a quest that vanished the instant it was finished is one nobody ever saw
    # themselves finish.
    tasks = [ COMPLETE_TUTORIAL, *tasks ] if pin_tutorial?(user)
    tasks = [ FIRST_PROJECT, *tasks ] if pin_first_project?(user)
    tasks = tasks.first(ON_THE_BOARD)

    tasks.map { |task| Standing.new(task, user) }
  end

  def self.find(key) = BY_KEY[key.to_s]

  def self.pin_first_project?(user) = user.projects.none? || user.tour_seen_at.nil?
  private_class_method :pin_first_project?

  # Plus the rest of the day it was finished on: the walk marks itself seen
  # without reloading the page.
  def self.pin_tutorial?(user)
    user.tour_seen_at.nil? || user.tour_seen_at.to_date == user.today
  end
  private_class_method :pin_tutorial?

  # Also what the celebration keys itself on, so finishing a task plays once in
  # the week rather than on every page load after it.
  def self.period(on) = on.to_date.to_time.to_i / (CADENCE_DAYS * 86_400)

  def self.rotation(user, on)
    seed = period(on) + user.id.to_i
    CATALOGUE.rotate(seed % CATALOGUE.length).first(ON_THE_BOARD)
  end
  private_class_method :rotation

  # Reads the ledger once at construction, so drawing a card's bar, count and
  # state does not ask three times.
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

    # Capped: a bar past its own end reads as a bug.
    def counted = done.clamp(0, target)

    def complete? = done >= target

    def remaining = [ target - done, 0 ].max
  end
end
