# frozen_string_literal: true

module Ui
  class SceneComponent < BaseComponent
    renders_many :lines, "LineComponent"
    renders_one :prompt
    # Separate slot: nesting the dice inside the step's <form> would be invalid HTML.
    renders_one :alert
    renders_one :aside
    renders_one :hud
    renders_many :choices, "ChoiceComponent"

    class LineComponent < BaseComponent
      attr_reader :speaker, :side, :background_url, :voice

      def initialize(speaker:, side: :npc, background_url: nil, voice: nil)
        @speaker = speaker
        @side = side == :you ? :you : :npc
        @background_url = background_url
        @voice = voice
      end

      def call
        tag.div(class: "scene__line", hidden: false, data: {
          scene_target: "line", speaker: speaker, side: side, background: background_url, voice: voice
        }.compact) do
          tag.span(speaker, class: "scene__line-speaker") + tag.div(content, class: "scene__line-body")
        end
      end
    end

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

    def initialize(background_url:, npc:, you:, open: false, repeat: false)
      @background_url = background_url
      @npc = npc
      @you = you
      @repeat = repeat
      @open = open
    end

    def play(scene, **bindings)
      scene.lines(**bindings).each do |line|
        with_line(speaker: line.speaker.name, side: line.side, voice: line.speaker.voice,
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
      { class: "scene",
        data: { controller: "scene", scene_open_value: open, scene_repeat_value: @repeat,
                scene_you_value: you.name, scene_npc_value: npc.name,
                scene_you_voice_value: you.voice, scene_npc_voice_value: npc.voice,
                action: "click->scene#advance" } }
    end

    def first_speaker = lines.first&.speaker

    def panel? = prompt? || alert? || aside?
  end
end
