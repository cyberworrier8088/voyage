# frozen_string_literal: true

module Dialogue
  class Character
    SIDES = %w[npc you].freeze

    attr_reader :key, :name, :portrait

    def initialize(key, attrs)
      @key = key.to_sym
      @name = attrs[:name]
      @portrait = attrs[:portrait]
      @side = attrs[:side].to_s
      @alt = attrs[:alt]
    end

    def side = SIDES.include?(@side) ? @side.to_sym : :npc

    # Empty by default: the dialogue text carries the content, so a
    # described portrait would just be noise for a screen reader.
    def alt = @alt ? Dialogue.render(@alt, name: name) : ""
  end
end
