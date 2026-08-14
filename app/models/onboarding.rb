# frozen_string_literal: true

# The character sheet's vocabulary, and the order of the way in.
#
# All of it lives here rather than in the controller or the views because three
# separate things need to agree on it: the form that offers the choices, the
# validation that accepts them, and the randomiser that invents them. Two of
# those three drifting apart is how you end up with a "Roll" button that
# produces a character the form will not save.
#
# Deliberately small. A participant is here to submit a project; the character
# is flavour that takes a minute, not a second app.
module Onboarding
  # Six of each, no more. The point is a quick, characterful choice, and a
  # dropdown of thirty is a chore rather than a decision.
  KINS = [
    [ "Hearthfolk", "Raised beside the fire. Steady hands, long memory." ],
    [ "Fenborn", "Out of the marshes. Patient, and hard to surprise." ],
    [ "Highreach", "From the peaks. Sees further than is comfortable." ],
    [ "Emberkin", "Born in a forge-town. Warm to the touch." ],
    [ "Driftling", "No fixed keep. Arrives with the weather." ],
    [ "Stonewrought", "More or less carved. Slow to move, harder to stop." ]
  ].freeze

  CALLINGS = [
    [ "Artificer", "Builds the thing that builds the thing." ],
    [ "Wayfinder", "Knows the road before the map does." ],
    [ "Chronicler", "Writes it down, so it happened." ],
    [ "Bulwark", "Stands in front of the problem." ],
    [ "Tinker", "Improves it until it breaks, then once more." ],
    [ "Lamplighter", "Goes first into the dark bits." ]
  ].freeze

  # Placeholder art, and honest about it: flat SVG silhouettes served straight
  # out of public/, the same way the hero and the map are. Swapping in real
  # portraits is a matter of replacing six files and touching nothing else.
  PORTRAITS = %w[ash birch cinder dusk fen quill].freeze

  def self.portrait_url(key) = "/portraits/#{key}.svg"

  # The script the way in is played from: the other half of the conversation,
  # the backdrops, and every word said on the way through. It is a file — see
  # `config/scenes/onboarding.yml` — so the words are not in here.
  SCENARIO = "onboarding"

  # The scenario with whoever turned up cast as themselves. Before the character
  # step is answered there is nobody to name and no face to show, so the blanks
  # fall through to the stranger the file describes.
  def self.script(user = nil)
    scenario = Dialogue.scenario(SCENARIO)
    return scenario if user.nil?

    scenario.starring(you: { name: user.character_name,
                             portrait: (portrait_url(user.portrait) if user.portrait.present?) })
  end

  # The four abilities. Every participant gets the same pool of points and
  # spends all of it across the four — spend up on one thing or spread it thin,
  # but the total is fixed, so nobody can out-build anybody by filling the form
  # in more greedily.
  ABILITIES = [
    [ :might, "Might", "Shipping the unglamorous part anyway." ],
    [ :craft, "Craft", "How close the thing lands to the thing you meant." ],
    [ :wits, "Wits", "Reading the error message properly the first time." ],
    [ :spirit, "Spirit", "Still being here on day nine." ]
  ].freeze

  ABILITY_KEYS = ABILITIES.map(&:first).freeze

  # Floor of 1 so nobody is a zero at anything, ceiling of 5 so the pool has to
  # be spread over at least three of the four. With four abilities that leaves
  # 4 points already committed and 6 genuinely free — enough to make a shape,
  # few enough to decide in a moment.
  ABILITY_MIN = 1
  ABILITY_MAX = 5
  ABILITY_POOL = 10

  STEPS = %w[character abilities first_project].freeze
  FIRST_STEP = STEPS.first
  LAST_STEP = STEPS.last

  # The last step is a briefing, not a form: there is nothing on it the dice
  # could decide.
  ROLLABLE_STEPS = %w[character abilities].freeze

  KIN_NAMES = KINS.map(&:first).freeze
  CALLING_NAMES = CALLINGS.map(&:first).freeze

  # Two syllables bolted together. Not clever, and it does not need to be: the
  # button exists so that someone who does not want to name a character can
  # stop thinking about it, which a list of pre-written names would also do
  # less well, because six of them repeat by lunchtime.
  NAME_HEADS = %w[Bram Corr Del Fen Hal Ives Mab Nix Oro Pell Ryn Sel Tam Vess Wyn Zel].freeze
  NAME_TAILS = %w[ric wyn dara mor thil vane sk drift holt marsh ember quill].freeze

  def self.random_name = "#{NAME_HEADS.sample}#{NAME_TAILS.sample}".capitalize

  # Everything the character step asks for, decided at once. Returns a hash
  # ready to hand to `update`, so the randomiser and the form write through the
  # same path and cannot disagree about what is valid.
  def self.random_character
    { character_name: random_name, kin: KIN_NAMES.sample,
      calling: CALLING_NAMES.sample, portrait: PORTRAITS.sample }
  end

  # Everyone at the floor, then the rest of the pool handed out one point at a
  # time to whichever abilities still have room. Built this way rather than by
  # picking four numbers and hoping, because it cannot produce a spread the
  # form would refuse: the floor, the ceiling and the total are all satisfied
  # by construction.
  def self.random_abilities
    spread = ABILITY_KEYS.index_with { ABILITY_MIN }

    (ABILITY_POOL - ABILITY_MIN * ABILITY_KEYS.size).times do
      spread[spread.keys.select { |key| spread[key] < ABILITY_MAX }.sample] += 1
    end

    spread
  end

  # What a spread says about somebody, in words. Aldren reads the shape of it
  # and never the sheet: "Craft, then" is a thing a person says, and "Might 3,
  # Craft 5, Wits 1, Spirit 1" is a character sheet being recited out loud.
  #
  # `:generalist` when nothing really leads — a point of daylight between the
  # best and the worst is not a specialism, and neither is being joint-best at
  # three things. Otherwise the one or two labels out in front. nil until every
  # ability has a number, so a half-filled user gets no line at all.
  def self.ability_shape(user)
    spread = ABILITIES.map { |key, label, _| [ label, user.public_send(key) ] }
    return if spread.any? { |_, value| value.nil? }

    best = spread.map(&:last).max
    leaders = spread.select { |_, value| value == best }.map(&:first)

    return :generalist if best - spread.map(&:last).min <= 1 || leaders.length > 2

    leaders
  end
end
