# frozen_string_literal: true

module Dialogue
  # Immutable and cached in production — starring returns a new copy, or one signed-in user's recast would leak into everyone else's stage.
  class Scenario
    attr_reader :key

    def initialize(key, data, cast = {})
      @key = key
      @data = data
      @cast = cast
    end

    def title = @data[:title]

    def starring(**overrides)
      recast = overrides.transform_values { |attrs| attrs.compact_blank.symbolize_keys }

      self.class.new(key, @data, @cast.deep_merge(recast))
    end

    def character(name)
      Character.new(name, Dialogue.fetch(@data[:cast], name, "character").merge(@cast[name.to_sym] || {}))
    end

    def background_url(name) = Dialogue.fetch(@data[:backgrounds], name, "background")

    def scene(name) = Scene.new(self, name, Dialogue.fetch(@data[:scenes], name, "scene"))

    def beat(name, **bindings) = Line.new(self, Dialogue.fetch(@data[:beats], name, "beat"), bindings)

    def fragment(group, name, **bindings)
      Dialogue.render(Dialogue.fetch(Dialogue.fetch(@data[:fragments], group, "fragment group"),
                                     name, "fragment"), bindings)
    end
  end
end
