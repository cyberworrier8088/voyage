# frozen_string_literal: true

# The character sheet's vocabulary, and the order of the way in. All in one
# place because three things have to agree on it: the form that offers the
# choices, the validation that accepts them, and the randomiser that invents
# them. Two of the three drifting apart is a "Roll" button that produces a
# character the form will not save.
module Onboarding
  # What you are. Four, named the way a table full of people who have played
  # one game or another already expects them to be named: the whole point of
  # this list is that nobody has to be told what it means. The line under each
  # is about building things, because that is what the program is.
  #
  # These replaced a "kin" and a "calling", six of each, invented for this app.
  # Two made-up words nobody could hold in their head is a character sheet
  # somebody fills in at random to get past it.
  CLASSES = [
    [ "Fighter", "Goes straight at it, and keeps going after it stops being fun." ],
    [ "Ranger", "Scouts the problem first. Rarely surprised by the same thing twice." ],
    [ "Wizard", "Reads the documentation. Then reads the source, because it was wrong." ],
    [ "Monk", "Practises the dull part until it stops being dull." ]
  ].freeze

  # What you belong to. Dealt rather than chosen, so it is a room you are put
  # in with strangers rather than another form field, and one word each so it
  # fits anywhere a name has to sit next to it.
  GUILDS = [
    [ "Ember", "Keeps the forge lit." ],
    [ "Tide", "Comes back, and comes back." ],
    [ "Thorn", "Small, and worth respecting." ],
    [ "Stone", "Still here." ]
  ].freeze

  # Placeholder art: flat SVG silhouettes out of public/, the same way the hero
  # and the map are. Real portraits mean replacing six files and nothing else.
  PORTRAITS = %w[ash birch cinder dusk fen quill].freeze

  def self.portrait_url(key) = "/portraits/#{key}.svg"

  # The script the way in is played from: the other half of the conversation,
  # the backdrops, and every word said on the way through. It is a file (see
  # `config/scenes/onboarding.yml`) so the words are not in here.
  SCENARIO = "onboarding"

  # The scenario with whoever turned up cast as themselves. Before the character
  # step is answered there is nobody to name and no face to show, so the blanks
  # fall through to the stranger the file describes.
  def self.script(user = nil)
    scenario = Dialogue.scenario(SCENARIO)
    return scenario if user.nil?

    # Gated on having said who you are, not on having a face: everybody is
    # dealt a silhouette at creation and most people arrive with a Slack
    # picture, so a face is no longer the thing that is missing before the
    # first answer. The name is.
    scenario.starring(you: { name: user.character_name,
                             portrait: (user.portrait_url if user.character?) })
  end

  STEPS = %w[character first_project].freeze
  FIRST_STEP = STEPS.first
  LAST_STEP = STEPS.last

  # The last step is an offer, not a form: there is nothing on it the dice
  # could decide.
  ROLLABLE_STEPS = %w[character].freeze

  CLASS_NAMES = CLASSES.map(&:first).freeze
  GUILD_NAMES = GUILDS.map(&:first).freeze

  # The whole of the assignment. A plain sample: there is no balancing to do,
  # because a guild confers nothing, and weighting it towards the emptiest one
  # would make the earliest sign-ups worth more than the rest.
  def self.random_guild = GUILD_NAMES.sample

  # Two syllables bolted together, rather than a list of pre-written names:
  # six of those repeat by lunchtime.
  NAME_HEADS = %w[Bram Corr Del Fen Hal Ives Mab Nix Oro Pell Ryn Sel Tam Vess Wyn Zel].freeze
  NAME_TAILS = %w[ric wyn dara mor thil vane sk drift holt marsh ember quill].freeze

  def self.random_name = "#{NAME_HEADS.sample}#{NAME_TAILS.sample}".capitalize

  # A hash ready to hand to `update`, so the randomiser and the form write
  # through the same path and cannot disagree about what is valid.
  def self.random_character
    { character_name: random_name, character_class: CLASS_NAMES.sample }
  end
end
