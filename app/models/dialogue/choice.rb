# frozen_string_literal: true

module Dialogue
  class Choice
    def initialize(data, bindings)
      @data = data
      @bindings = bindings
    end

    def say = render(:say)
    def reply = render(:reply)
    def field = @data[:field]
    def value = @data[:value]
    def submit = @data[:submit]
    # Seconds after the menu opens before this answer is offered.
    def after = @data[:after]

    # While the answer is said: `figure` for you, `npc_figure` for the other speaker.
    def say_figure_for(side) = side == :you ? @data[:figure] : @data[:npc_figure]

    # While the reply is said: `reply_figure` for the other speaker, `reply_you_figure` for you.
    def reply_figure_for(side) = side == :you ? @data[:reply_you_figure] : @data[:reply_figure]

    private

    def render(key)
      Dialogue.render(@data[key], @bindings) if @data[key]
    end
  end
end
