# frozen_string_literal: true

# Character sheet vocabulary and onboarding step order, kept in one place so
# the form, validation, and randomiser all agree.
module Onboarding
  CLASSES = [
    [ "Fighter", "Goes straight at it, and keeps going after it stops being fun." ],
    [ "Ranger", "Scouts the problem first. Rarely surprised by the same thing twice." ],
    [ "Wizard", "Reads the documentation. Then reads the source, because it was wrong." ],
    [ "Monk", "Practises the dull part until it stops being dull." ]
  ].freeze

  # Dealt, not chosen — not a form field. One word each, to fit beside a name.
  GUILDS = [
    [ "Ember", "Keeps the forge lit." ],
    [ "Tide", "Comes back, and comes back." ],
    [ "Thorn", "Small, and worth respecting." ],
    [ "Stone", "Still here." ]
  ].freeze

  # Placeholder silhouettes out of public/. Real portraits mean replacing six
  # files and nothing else.
  PORTRAITS = %w[ash birch cinder dusk fen quill].freeze

  def self.portrait_url(key) = "/portraits/#{key}.svg"

  # Every word said on the way through lives in `config/scenes/onboarding.yml`
  # rather than here.
  SCENARIO = "onboarding"

  # Before the character step is answered the blanks fall through to the
  # stranger the file describes.
  def self.script(user = nil)
    scenario = Dialogue.scenario(SCENARIO)
    return scenario if user.nil?

    # Gated on username, not portrait — everyone has a silhouette from creation.
    scenario.starring(you: { name: user.username.present? ? "@#{user.username}" : nil,
                             portrait: (user.portrait_url if user.username.present?) })
  end

  STEPS = %w[character first_project].freeze
  FIRST_STEP = STEPS.first
  LAST_STEP = STEPS.last

  CLASS_NAMES = CLASSES.map(&:first).freeze
  GUILD_NAMES = GUILDS.map(&:first).freeze

  # A plain sample: a guild confers nothing, so there is nothing to balance.
  def self.random_guild = GUILD_NAMES.sample
end
