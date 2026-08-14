# frozen_string_literal: true

module Dialogue
  # One file's worth of script: who is in it, where it happens, and everything
  # anybody says.
  #
  # Immutable, and cached in production, so `starring` hands back a copy rather
  # than editing the cast in place — otherwise one signed-in participant's face
  # would end up on everybody's stage.
  class Scenario
    attr_reader :key

    def initialize(key, data, cast = {})
      @key = key
      @data = data
      @cast = cast
    end

    def title = @data[:title]

    # The same scenario with somebody recast: a name, a face, or both.
    #
    #   script.starring(you: { name: "Bramwyn", portrait: "/portraits/fen.svg" })
    #
    # This is how a script written once is played by whoever turned up. Blank
    # values are dropped, so a half-made character keeps the file's defaults
    # rather than getting a nameless plate.
    def starring(**overrides)
      recast = overrides.transform_values { |attrs| attrs.compact_blank.symbolize_keys }

      self.class.new(key, @data, @cast.deep_merge(recast))
    end

    def character(name)
      Character.new(name, Dialogue.fetch(@data[:cast], name, "character").merge(@cast[name.to_sym] || {}))
    end

    def background_url(name) = Dialogue.fetch(@data[:backgrounds], name, "background")

    def scene(name) = Scene.new(self, name, Dialogue.fetch(@data[:scenes], name, "scene"))

    # A line that belongs to no scene — a recap, an aside, an interjection the
    # app decides on rather than the script.
    def beat(name, **bindings) = Line.new(self, Dialogue.fetch(@data[:beats], name, "beat"), bindings)

    # One of a set of sentences the app chooses between. The choosing has rules
    # behind it and stays in Ruby; only the words are in the file.
    def fragment(group, name, **bindings)
      Dialogue.render(Dialogue.fetch(Dialogue.fetch(@data[:fragments], group, "fragment group"),
                                     name, "fragment"), bindings)
    end
  end
end
