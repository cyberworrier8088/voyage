# frozen_string_literal: true

# The tasks on the board, what each pays, and how far along somebody is.
#
# Everything here counts *acts*, never durations: paying for time would put
# tracked seconds back in the middle of the progression layer.
#
# A quest is either public or internal. A public one is drawn on the board and
# pays what its `coins` says. An internal one is a checkpoint for the people
# running the round: it is never drawn, never pays, and exists so the Airtable
# export can say when somebody reached it.
module Quests
  # `done` takes a user and returns how many they have. `at` takes a user and
  # returns when they finished, or nil. `route` is a route helper name, for the
  # few cards that link somewhere rather than only describing something. `airtable_field` is the
  # column this quest writes in the export, and only the quests worth reporting
  # as checkpoints have one: a repeat of something already reported, like
  # shipping a third project when the first is already a column, is not a
  # checkpoint anybody reads.
  Task = Data.define(:key, :name, :line, :glyph, :coins, :target, :done, :at,
                     :route, :internal, :airtable_field) do
    def initialize(route: nil, internal: false, airtable_field: nil, at: nil, **) = super

    def link? = route.present?

    def internal? = internal

    def synced? = airtable_field.present?
  end

  # The created_at of the entry that finished the job, so a quest wanting more
  # than one reports the one that finished it rather than the one that started
  # it.
  def self.nth_entry_at(kind, target)
    lambda do |user|
      LedgerEntry.where(user: user, kind: kind).order(:created_at, :id)
           .offset(target - 1).limit(1).pick(:created_at)
    end
  end

  # Same shape for the quests counting records rather than ledger entries.
  def self.nth_project_at(target)
    ->(user) { user.projects.order(:created_at, :id).offset(target - 1).limit(1).pick(:created_at) }
  end

  CATALOGUE = [
    Task.new(
      key: "ship_one", name: "Ship something",
      line: "Ship a project so a reviewer can look at it.",
      glyph: "⚑", coins: LedgerEntry::COIN_VALUES.fetch("shipped"), target: 1,
      airtable_field: "voyageShippedFirstProject",
      done: ->(user) { LedgerEntry.where(user: user, kind: :shipped).count },
      at: nth_entry_at(:shipped, 1)
    ),
    Task.new(
      key: "devlog_one", name: "Write a devlog",
      line: "Post one devlog and get it approved.",
      glyph: "✎", coins: LedgerEntry::COIN_VALUES.fetch("devlogged"), target: 1,
      airtable_field: "voyageWroteDevlog",
      done: ->(user) { LedgerEntry.where(user: user, kind: :devlogged).count },
      at: nth_entry_at(:devlogged, 1)
    ),
    Task.new(
      key: "draft_two", name: "Start a second project",
      line: "Have two projects on the go at once.",
      glyph: "☰", coins: LedgerEntry::COIN_VALUES.fetch("first_project_created"), target: 2,
      done: ->(user) { user.projects.count }
    ),
    Task.new(
      key: "ship_three", name: "Ship three projects",
      line: "Ship three of them before the round closes.",
      glyph: "⚔", coins: LedgerEntry::COIN_VALUES.fetch("shipped") * 3, target: 3,
      done: ->(user) { LedgerEntry.where(user: user, kind: :shipped).count }
    ),
    Task.new(
      key: "revise_one", name: "Fix one and send it back",
      line: "Rework a project that was rejected, then ship it again.",
      glyph: "⟲", coins: LedgerEntry::COIN_VALUES.fetch("reshipped"), target: 1,
      airtable_field: "voyageReshipped",
      done: ->(user) { LedgerEntry.where(user: user, kind: :reshipped).count },
      at: nth_entry_at(:reshipped, 1)
    )
  ].freeze

  # Off the rotation: it happens once, so it is pinned rather than waited for.
  FIRST_PROJECT = Task.new(
    key: "first_project", name: "Make your first project",
    line: "Start it with a name and a sentence. Everything else can come later.",
    glyph: "✦", coins: LedgerEntry::COIN_VALUES.fetch("first_project_created"), target: 1,
    airtable_field: "voyageFirstProject",
    done: ->(user) { user.projects.count },
    at: nth_project_at(1), route: :new_project_path
  )

  # The other one-off. Finishing the walkthrough is what finishes onboarding,
  # so this quest and that entry are the same act.
  COMPLETE_TUTORIAL = Task.new(
    key: "complete_tutorial", name: "Complete the tutorial",
    line: "Let Aldren walk you round the app. It takes a minute, and it pays.",
    glyph: "◈", coins: LedgerEntry::COIN_VALUES.fetch("onboarding_completed"), target: 1,
    airtable_field: "voyageOnboardingCompleted",
    done: ->(user) { LedgerEntry.where(user: user, kind: :onboarding_completed).count },
    at: nth_entry_at(:onboarding_completed, 1)
  )

  # Checkpoints, not quests anybody is shown. Kept out of CATALOGUE because
  # `rotation` divides by its length: mixing these in would reshuffle every
  # existing board. `coins: 0` because an internal quest pays nothing; where one
  # of these has a number next to it, the number was paid by the act itself.
  INTERNAL = [
    Task.new(
      key: "first_approval", name: "First approval",
      line: "A reviewer signed off their first submission.",
      glyph: "✔", coins: 0, target: 1, internal: true,
      airtable_field: "voyageFirstApproval",
      done: ->(user) { LedgerEntry.where(user: user, kind: :approved).count },
      at: nth_entry_at(:approved, 1)
    )
  ].freeze

  BY_KEY = CATALOGUE.index_by(&:key)
                    .merge(INTERNAL.index_by(&:key))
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

  # Every quest the export has a column for, internal and public alike, in a
  # stable order so the Airtable schema does not churn.
  def self.synced = BY_KEY.values.select(&:synced?).sort_by(&:airtable_field)

  # Nil until it is finished, so a half-done quest writes an empty cell rather
  # than a date that means nothing.
  def self.completed_at(user, task) = task.at&.call(user)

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
    def link? = task.link?
    def first? = task.key == FIRST_PROJECT.key
    def tutorial? = task.key == COMPLETE_TUTORIAL.key

    # Capped: a bar past its own end reads as a bug.
    def counted = done.clamp(0, target)

    def complete? = done >= target

    def remaining = [ target - done, 0 ].max
  end
end
