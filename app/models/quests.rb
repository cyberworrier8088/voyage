# frozen_string_literal: true

# Tasks on the quest board: what each pays and how progress toward it is
# tracked. Counts *acts*, never durations. A quest is public (drawn on the
# board, pays `coins`) or internal (a checkpoint for the Airtable export,
# never drawn, never pays).
module Quests
  # `done`/`at` take a user and return count/completion-date. `route` is a
  # route helper name for the few cards that link somewhere. `airtable_field`
  # is the export column — only set for checkpoints worth reporting.
  Task = Data.define(:key, :name, :line, :glyph, :coins, :target, :done, :at,
                     :route, :internal, :airtable_field) do
    def initialize(route: nil, internal: false, airtable_field: nil, at: nil, **) = super

    def link? = route.present?

    def internal? = internal

    def synced? = airtable_field.present?
  end

  # created_at of the Nth-matching entry, so a quest needing several reports
  # the one that finished it, not the one that started it.
  def self.nth_entry_at(kind, target)
    lambda do |user|
      LedgerEntry.where(user: user, kind: kind).order(:created_at, :id)
           .offset(target - 1).limit(1).pick(:created_at)
    end
  end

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

  # Pinned rather than rotated in — happens once.
  FIRST_PROJECT = Task.new(
    key: "first_project", name: "Make your first project",
    line: "Start it with a name and a sentence. Everything else can come later.",
    glyph: "✦", coins: LedgerEntry::COIN_VALUES.fetch("first_project_created"), target: 1,
    airtable_field: "voyageFirstProject",
    done: ->(user) { user.projects.count },
    at: nth_project_at(1), route: :new_project_path
  )

  # Finishing the walkthrough is what finishes onboarding — same act.
  COMPLETE_TUTORIAL = Task.new(
    key: "complete_tutorial", name: "Complete the tutorial",
    line: "Let Aldren walk you round the app. It takes a minute, and it pays.",
    glyph: "◈", coins: LedgerEntry::COIN_VALUES.fetch("onboarding_completed"), target: 1,
    airtable_field: "voyageOnboardingCompleted",
    done: ->(user) { LedgerEntry.where(user: user, kind: :onboarding_completed).count },
    at: nth_entry_at(:onboarding_completed, 1)
  )

  # Kept out of CATALOGUE — `rotation` divides by its length, so mixing these
  # in would reshuffle every existing board. `coins: 0`: internal quests never
  # pay; the act itself does, if anything.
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

  # Deterministic from date+user, not random or stored, so the board doesn't
  # reshuffle mid-week for the same person.
  def self.board(user, on: nil)
    on ||= user.today
    tasks = rotation(user, on)
    # Held pinned through the walkthrough so it doesn't vanish the instant it's finished.
    tasks = [ COMPLETE_TUTORIAL, *tasks ] if pin_tutorial?(user)
    tasks = [ FIRST_PROJECT, *tasks ] if pin_first_project?(user)
    tasks = tasks.first(ON_THE_BOARD)

    tasks.map { |task| Standing.new(task, user) }
  end

  def self.find(key) = BY_KEY[key.to_s]

  # Sorted for a stable Airtable schema (no column-order churn).
  def self.synced = BY_KEY.values.select(&:synced?).sort_by(&:airtable_field)

  # Nil until finished — an empty cell, not a meaningless date.
  def self.completed_at(user, task) = task.at&.call(user)

  def self.pin_first_project?(user) = user.projects.none? || user.tour_seen_at.nil?
  private_class_method :pin_first_project?

  # Includes the rest of the day it finished, since the walk marks itself
  # seen without a page reload.
  def self.pin_tutorial?(user)
    user.tour_seen_at.nil? || user.tour_seen_at.to_date == user.today
  end
  private_class_method :pin_tutorial?

  # Also what the celebration animation keys on, so it plays once per week.
  def self.period(on) = on.to_date.to_time.to_i / (CADENCE_DAYS * 86_400)

  def self.rotation(user, on)
    seed = period(on) + user.id.to_i
    CATALOGUE.rotate(seed % CATALOGUE.length).first(ON_THE_BOARD)
  end
  private_class_method :rotation

  # Reads the ledger once at construction, not once per rendered field.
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

    # Capped: a bar past its own end reads as a bug.
    def counted = done.clamp(0, target)

    def complete? = done >= target

    def remaining = [ target - done, 0 ].max
  end
end
