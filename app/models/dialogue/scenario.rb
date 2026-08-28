# frozen_string_literal: true

module Dialogue
  # One script file: cast, backgrounds, scenes, and lines.
  #
  # Immutable and cached in production — `starring` returns a new copy
  # instead of mutating @cast, or one signed-in user's recast would leak
  # into everyone else's stage.
  class Scenario
    attr_reader :key

    def initialize(key, data, cast = {})
      @key = key
      @data = data
      @cast = cast
    end

    def title = @data[:title]

    # Recasts a character (name, portrait, or both):
    #
    #   script.starring(you: { name: "Bramwyn", portrait: "/portraits/fen.svg" })
    #
    # Blank values dropped, so a partial override keeps the file's defaults.
    def starring(**overrides)
      recast = overrides.transform_values { |attrs| attrs.compact_blank.symbolize_keys }

      self.class.new(key, @data, @cast.deep_merge(recast))
    end

    def character(name)
      Character.new(name, Dialogue.fetch(@data[:cast], name, "character").merge(@cast[name.to_sym] || {}))
    end

    def background_url(name) = Dialogue.fetch(@data[:backgrounds], name, "background")

    def scene(name) = Scene.new(self, name, Dialogue.fetch(@data[:scenes], name, "scene"))

    # A line that belongs to no scene: a recap, an aside, an interjection the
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
