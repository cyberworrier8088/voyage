# frozen_string_literal: true

module Ui
  # The visual-novel stage. Hand it a `Dialogue::Scene` and it plays it, or
  # hand it lines one at a time.
  #
  #   render Ui::SceneComponent.new(background_url: script.background_url("noticeboard"),
  #                                 npc: script.character(:aldren),
  #                                 you: script.character(:you)) do |stage|
  #     stage.play script.scene("character")
  #     stage.with_prompt { render "form" }
  #   end
  #
  # Everything works with the controller dead: without JavaScript every line is
  # on the page at once, labelled with who said it, and the prompt is open
  # underneath. `scene_controller.js` turns that into one line at a time.
  class SceneComponent < BaseComponent
    renders_many :lines, "LineComponent"
    renders_one :prompt
    # Separate slots because the dice have to land *outside* the step's form.
    renders_one :alert
    renders_one :aside
    renders_one :hud
    renders_many :choices, "ChoiceComponent"

    # `side` decides who is lit; `background` swaps the backdrop as the scene
    # reaches this line, which is how one step shows three places.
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
          # For a no-JavaScript reader; hidden once the nameplate exists.
          tag.span(speaker, class: "scene__line-speaker") + tag.div(content, class: "scene__line-body")
        end
      end
    end

    # `reply` is what he says back, and `field`/`value` fill in the part of the
    # form it answered. Flavour only: the form decides what is saved, which is
    # why these can simply vanish without JavaScript.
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

    def initialize(background_url:, npc:, you:, open: false, **options)
      @background_url = background_url
      @npc = npc
      @you = you
      @open = open
      @options = options
    end

    # Called for its effect on the slots, so it belongs inside the render block.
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

    def panel? = prompt? || alert? || aside?
  end
end
