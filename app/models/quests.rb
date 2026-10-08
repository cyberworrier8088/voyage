# frozen_string_literal: true

module Quests
  Task = Data.define(:key, :name, :line, :glyph, :coins, :target, :done, :at,
                     :route, :internal, :airtable_field) do
    def initialize(line: nil, route: nil, internal: false, airtable_field: nil, at: nil, **) = super

    def link? = route.present?

    def internal? = internal

    def synced? = airtable_field.present?
  end

  def self.nth_entry_at(kind, target)
    lambda do |user|
      LedgerEntry.where(user: user, kind: kind).order(:created_at, :id)
           .offset(target - 1).limit(1).pick(:created_at)
    end
  end

  def self.nth_project_at(target)
    ->(user) { user.projects.real.order(:created_at, :id).offset(target - 1).limit(1).pick(:created_at) }
  end

  CATALOGUE = [
    Task.new(
      key: "ship_one", name: "Ship something",
      line: "Create a project and ship it!",
      glyph: "⚑", coins: LedgerEntry::COIN_VALUES.fetch("shipped"), target: 1,
      airtable_field: "voyageShippedFirstProject",
      done: ->(user) { LedgerEntry.where(user: user, kind: :shipped).count },
      at: nth_entry_at(:shipped, 1)
    ),
    Task.new(
      key: "devlog_one", name: "Write a devlog",
      line: "Write one devlog for a project, ship your project and have it approved.",
      glyph: "✎", coins: LedgerEntry::COIN_VALUES.fetch("devlogged"), target: 1,
      airtable_field: "voyageWroteDevlog",
      done: ->(user) { LedgerEntry.where(user: user, kind: :devlogged).count },
      at: nth_entry_at(:devlogged, 1)
    ),
    Task.new(
      key: "draft_two", name: "Start a second project",
      line: "Have two projects created at once.",
      glyph: "☰", coins: LedgerEntry::COIN_VALUES.fetch("first_project_created"), target: 2,
      done: ->(user) { user.projects.real.count }
    ),
    Task.new(
      key: "ship_three", name: "Ship three projects",
      glyph: "⚔", coins: LedgerEntry::COIN_VALUES.fetch("shipped") * 3, target: 3,
      done: ->(user) { LedgerEntry.where(user: user, kind: :shipped).count }
    ),
    Task.new(
      key: "revise_one", name: "Reship a rejected project",
      line: "Fix a rejected project and ship it again.",
      glyph: "⟲", coins: LedgerEntry::COIN_VALUES.fetch("reshipped"), target: 1,
      airtable_field: "voyageReshipped",
      done: ->(user) { LedgerEntry.where(user: user, kind: :reshipped).count },
      at: nth_entry_at(:reshipped, 1)
    )
  ].freeze

  FIRST_PROJECT = Task.new(
    key: "first_project", name: "Make your first project",
    line: "Start your first project!",
    glyph: "✦", coins: LedgerEntry::COIN_VALUES.fetch("first_project_created"), target: 1,
    airtable_field: "voyageFirstProject",
    done: ->(user) { user.projects.real.count },
    at: nth_project_at(1), route: :new_project_path
  )

  # Finishing the walkthrough is what finishes onboarding — same act.
  COMPLETE_TUTORIAL = Task.new(
    key: "complete_tutorial", name: "Complete the tutorial",
    line: "Complete the tutorial with Cecil.",
    glyph: "◈", coins: LedgerEntry::COIN_VALUES.fetch("onboarding_completed"), target: 1,
    airtable_field: "voyageOnboardingCompleted",
    done: ->(user) { LedgerEntry.where(user: user, kind: :onboarding_completed).count },
    at: nth_entry_at(:onboarding_completed, 1)
  )

  CONNECT_HACKATIME = Task.new(
    key: "connect_hackatime", name: "Connect Hackatime",
    line: "Link your account so your coding hours get counted.",
    glyph: "⌛", coins: 0, target: 1,
    done: ->(user) { user.hackatime_connected? ? 1 : 0 },
    route: :profile_settings_path
  )

  # Kept out of CATALOGUE: `rotation` divides by its length, so mixing internal quests in would reshuffle every existing board.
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
                           COMPLETE_TUTORIAL.key => COMPLETE_TUTORIAL,
                           CONNECT_HACKATIME.key => CONNECT_HACKATIME).freeze

  ON_THE_BOARD = 3

  CADENCE_DAYS = 7

  # Deterministic from date+user, not random or stored, so the board does not reshuffle mid-week for the same person.
  def self.board(user, on: nil)
    on ||= user.today
    tasks = rotation(user, on)
    tasks = [ CONNECT_HACKATIME, *tasks ] unless user.hackatime_connected?
    tasks = [ COMPLETE_TUTORIAL, *tasks ] if pin_tutorial?(user)
    tasks = [ FIRST_PROJECT, *tasks ] if pin_first_project?(user)
    tasks = tasks.first(ON_THE_BOARD)

    tasks.map { |task| Standing.new(task, user) }
  end

  def self.find(key) = BY_KEY[key.to_s]

  def self.synced = BY_KEY.values.select(&:synced?).sort_by(&:airtable_field)

  def self.completed_at(user, task) = task.at&.call(user)

  def self.pin_first_project?(user) = user.projects.real.none? || user.tour_seen_at.nil?
  private_class_method :pin_first_project?

  def self.pin_tutorial?(user)
    user.tour_seen_at.nil? || user.tour_seen_at.to_date == user.today
  end
  private_class_method :pin_tutorial?

  def self.period(on) = on.to_date.to_time.to_i / (CADENCE_DAYS * 86_400)

  def self.rotation(user, on)
    seed = period(on) + user.id.to_i
    CATALOGUE.rotate(seed % CATALOGUE.length).first(ON_THE_BOARD)
  end
  private_class_method :rotation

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

    def counted = done.clamp(0, target)

    def complete? = done >= target

    def remaining = [ target - done, 0 ].max
  end
end
