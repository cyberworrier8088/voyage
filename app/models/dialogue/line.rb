# frozen_string_literal: true

module Dialogue
  class Line
    def initialize(scenario, data, bindings)
      @scenario = scenario
      @data = data
      @bindings = bindings
    end

    def speaker = @scenario.character(@data[:speaker])

    def side = speaker.side

    def text = Dialogue.render(@data[:text], @bindings)

    def background_url
      @scenario.background_url(@data[:background]) if @data[:background]
    end
  end
end
