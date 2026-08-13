# frozen_string_literal: true

module Dialogue
  # One beat. Who says it, what they say, and — if the conversation moves — where
  # the rest of it happens.
  class Line
    def initialize(scenario, data, bindings)
      @scenario = scenario
      @data = data
      @bindings = bindings
    end

    def speaker = @scenario.character(@data[:speaker])

    def side = speaker.side

    def text = Dialogue.render(@data[:text], @bindings)

    # nil unless this line moves the scene somewhere else, which is what lets one
    # conversation cross three rooms without three pages.
    def background_url
      @scenario.background_url(@data[:background]) if @data[:background]
    end
  end
end
