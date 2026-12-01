# frozen_string_literal: true

module Dialogue
  class Scene
    def initialize(scenario, key, data)
      @scenario = scenario
      @key = key
      @data = data
    end

    def background_url = @scenario.background_url(@data[:background])

    def focus = @data[:focus]

    def figure = @data[:figure]

    def npc_figure = @data[:npc_figure]

    def fade_in? = @data[:fade_in] == true

    def ambience = @data[:ambience]

    def lines(**bindings)
      Array(@data[:lines]).map { |line| Line.new(@scenario, line, bindings) }
    end

    def choices(**bindings)
      Array(@data[:choices]).map { |choice| Choice.new(choice, bindings) }
    end
  end
end
