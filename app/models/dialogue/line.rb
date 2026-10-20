# frozen_string_literal: true

module Dialogue
  class Line
    def initialize(scenario, data, bindings)
      @scenario = scenario
      @data = data
      @bindings = bindings
    end

    def speaker = @scenario.character(@data[:speaker])

    def name = @data[:as] || speaker.name

    def side = speaker.side

    def text = Dialogue.render(@data[:text], @bindings)

    def background_url
      @scenario.background_url(@data[:background]) if @data[:background]
    end

    def focus = @data[:focus]

    def figure = @data[:figure]

    # Seconds into a video backdrop at which it pauses once this line is reached.
    def hold_at = @data[:hold_at]

    # Answers offered after this line; whichever is picked, the scene carries on with the next line.
    def choices
      Array(@data[:choices]).map { |choice| Choice.new(choice, @bindings) }
    end
  end
end
