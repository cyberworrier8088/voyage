# frozen_string_literal: true

module Onboarding
  # Self-reported during onboarding; never shown on a profile.
  EXPERIENCE_LEVELS = {
    "experienced" => "Very experienced",
    "beginner" => "Kind of new to coding and hardware",
    "unsure" => "Free this week and giving it a go"
  }.freeze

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
