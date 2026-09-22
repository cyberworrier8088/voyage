# frozen_string_literal: true

module Dialogue
  class Character
    SIDES = %w[npc you].freeze

    attr_reader :key, :name, :portrait, :voice

    def initialize(key, attrs)
      @key = key.to_sym
      @name = attrs[:name]
      @portrait = attrs[:portrait]
      @voice = attrs[:voice]
      @side = attrs[:side].to_s
      @alt = attrs[:alt]
    end

    def side = SIDES.include?(@side) ? @side.to_sym : :npc

    def alt = @alt ? Dialogue.render(@alt, name: name) : ""
  end
end
