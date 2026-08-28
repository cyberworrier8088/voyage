# frozen_string_literal: true

module Dialogue
  # Bindings are passed per-call, not stored, since the same scene is played
  # by every participant with different values.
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
