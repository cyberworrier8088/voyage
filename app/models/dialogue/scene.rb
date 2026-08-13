# frozen_string_literal: true

module Dialogue
  # One conversation: the backdrop it opens on, the lines in order, and whatever
  # can be said back at the end of them.
  #
  # Bindings are passed in at the last moment rather than held on the scene,
  # because the same scene is played by every participant and only the values
  # differ.
  class Scene
    def initialize(scenario, key, data)
      @scenario = scenario
      @key = key
      @data = data
    end

    def background_url = @scenario.background_url(@data[:background])

    def lines(**bindings)
      Array(@data[:lines]).map { |line| Line.new(@scenario, line, bindings) }
    end

    def choices(**bindings)
      Array(@data[:choices]).map { |choice| Choice.new(choice, bindings) }
    end
  end
end
