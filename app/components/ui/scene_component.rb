# frozen_string_literal: true

module Ui
  # The visual-novel stage: a backdrop, the person talking standing in front of
  # it, a text box across the bottom that you click to advance, and a panel that
  # slides in over the scene when the scene wants something from you.
  #
  # It knows nothing about any particular conversation. Hand it a
  # `Dialogue::Scene` and it plays it; hand it lines one at a time and it plays
  # those instead.
  #
  #   script = Dialogue.scenario("onboarding")
  #
  #   render Ui::SceneComponent.new(background_url: script.background_url("hall"),
  #                                 npc: script.character(:aldren),
  #                                 you: script.character(:you)) do |stage|
  #     stage.play script.scene("character")
  #     stage.with_prompt { render "form" }
  #   end
  #
  # Everything here works with the controller dead. Without JavaScript every
  # line is on the page at once, each one labelled with who said it, and the
  # prompt is open underneath: a slower read of the same scene, never a dead
  # end. `scene_controller.js` is what turns that into one line at a time.
  class SceneComponent < BaseComponent
    renders_many :lines, "LineComponent"
    # What the scene is asking for: a form, or the door out. Optional — a beat
    # can be pure talk.
    renders_one :prompt
    # The two things that belong in the panel but not to the step: whatever the
    # server refused, above the form, and the dice, below it. Separate slots
    # rather than one block because they have different owners — the shell
    # writes these, the step writes the prompt — and because the dice have to
    # land *outside* the step's `<form>`, which a single block could not
    # promise.
    renders_one :alert
    renders_one :aside
    renders_one :hud
    # What you can say back, when the scene wants an answer in words rather
    # than in a form. Shown after the last line, in place of the panel.
    renders_many :choices, "ChoiceComponent"

    # One beat of dialogue. `side` decides who is lit; `background` swaps the
    # backdrop as the scene reaches this line, which is how the last step shows
    # three places without three pages.
    class LineComponent < BaseComponent
      attr_reader :speaker, :side, :background_url

      def initialize(speaker:, side: :npc, background_url: nil)
        @speaker = speaker
        @side = side == :you ? :you : :npc
        @background_url = background_url
      end

      def call
        tag.div(class: "scene__line", hidden: false, data: {
          scene_target: "line", speaker: speaker, side: side, background: background_url
        }.compact) do
          # The label is how a no-JavaScript reader knows who is talking; with
          # the controller alive the nameplate says it instead and this is
          # hidden. Two ways to say one thing, never both at once.
          tag.span(speaker, class: "scene__line-speaker") + tag.div(content, class: "scene__line-body")
        end
      end
    end

    # One thing you can say back. The label is the line itself, because that is
    # what picking it makes you say; `reply` is what he says to it, and
    # `field`/`value` let a choice fill in the part of the form it has just
    # answered — you can still change it in the panel afterwards.
    #
    # Flavour, and only flavour: the form underneath is the thing that decides
    # what is saved, which is why these are allowed to be invisible without
    # JavaScript rather than needing a no-script path of their own.
    class ChoiceComponent < BaseComponent
      def initialize(say:, reply: nil, field: nil, value: nil)
        @say = say
        @reply = reply
        @field = field
        @value = value
      end

      def call
        tag.button(@say, type: :button, class: "choice", role: "menuitem", tabindex: -1,
                   data: { scene_target: "choice",
                           action: "click->scene#pick keydown->scene#navigate",
                           say: @say, reply: @reply, field: @field, value: @value }.compact)
      end
    end

    # `npc` and `you` are the two `Dialogue::Character`s on the stage: their
    # faces stand on it the whole time and their names go on the plate, including
    # for the beats the browser writes itself — picking an answer puts your line
    # and the reply in the box, and the server rendered neither.
    def initialize(background_url:, npc:, you:, open: false, **options)
      @background_url = background_url
      @npc = npc
      @you = you
      # Skip the talking and open the prompt straight away: you have been on
      # this step before, and making somebody click through the same four lines
      # after every failed submit is how a scene becomes a chore.
      @open = open
      @options = options
    end

    # Pours a scripted scene onto the stage: every line, then everything that
    # can be said back. Called for its effect on the slots, so it belongs inside
    # the render block with the rest of them.
    def play(scene, **bindings)
      scene.lines(**bindings).each do |line|
        with_line(speaker: line.speaker.name, side: line.side,
                  background_url: line.background_url) { line.text }
      end

      scene.choices(**bindings).each do |choice|
        with_choice(say: choice.say, reply: choice.reply,
                    field: choice.field, value: choice.value)
      end
    end

    private

    attr_reader :background_url, :npc, :you, :open

    def wrapper_attrs
      merge_attrs("scene", @options.merge(
        data: { controller: "scene", scene_open_value: open,
                scene_you_value: you.name, scene_npc_value: npc.name,
                action: "click->scene#advance" }
      ))
    end

    def first_speaker = lines.first&.speaker

    # No panel at all rather than an empty chamfered box floating over the
    # scene: a beat with nothing to fill in is pure talk.
    def panel? = prompt? || alert? || aside?
  end
end
