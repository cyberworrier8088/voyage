# frozen_string_literal: true

module Onboarding
  # Self-reported during onboarding; never shown on a profile.
  EXPERIENCE_LEVELS = {
    "experienced" => "Very experienced",
    "beginner" => "Kind of new to coding and hardware",
    "unsure" => "Unsure"
  }.freeze

  STARTERS = {
    "beginner" => [
      { key: "website", title: "Personal website",
        pitch: "A small website with a page about you and a page for the things you've made.",
        description: "A website about me and the things I've made." },
      { key: "quiz_game", title: "Quiz game",
        pitch: "A text quiz about a book, TV show, or topic that you're interested in that asks questions and keeps track of your score.",
        description: "A quiz about something I like." },
      { key: "study_timer", title: "Study timer",
        pitch: "A timer page that counts down work sessions and breaks so you can focus.",
        description: "A study timer that keeps track of my tasks, assignments and events." }
    ],
    "experienced" => [
      { key: "cli_tool", title: "Command line tool",
        pitch: "A tool you run in the terminal that fixes one annoying task you do all the time.",
        description: "A command line tool that automates a task I do often." },
      { key: "game_engine", title: "Tiny game engine",
        pitch: "A 2D engine with a game loop, sprites and collisions (bonus points for making a working game!).",
        description: "A small 2D game engine with sprites and collisions (bonus points for making a working game!)." },
      { key: "desk_gadget", title: "Desk gadget",
        pitch: "A microcontroller build with a sensor and a display that shows live data on your desk.",
        description: "A small hardware gadget built around a microcontroller." }
    ]
  }.freeze

  def self.starters_for(experience_level)
    STARTERS.fetch(experience_level == "experienced" ? "experienced" : "beginner")
  end

  GUILDS = [
    [ "Ember", "Keeps the forge lit." ],
    [ "Tide", "Comes back, and comes back." ],
    [ "Thorn", "Small, and worth respecting." ],
    [ "Stone", "Still here." ]
  ].freeze

  PORTRAITS = %w[ash birch cinder dusk fen quill].freeze

  def self.portrait_url(key) = "/portraits/#{key}.svg"

  SCENARIO = "onboarding"

  def self.script(user = nil)
    scenario = Dialogue.scenario(SCENARIO)
    return scenario if user.nil?

    scenario.starring(you: { name: user.username.present? ? "@#{user.username}" : nil,
                             portrait: (user.portrait_url if user.username.present?) })
  end

  STEPS = %w[character first_project].freeze
  FIRST_STEP = STEPS.first
  LAST_STEP = STEPS.last

  GUILD_NAMES = GUILDS.map(&:first).freeze

  def self.random_guild = GUILD_NAMES.sample
end
