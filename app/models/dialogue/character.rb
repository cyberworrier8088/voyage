# frozen_string_literal: true

module Dialogue
  # Somebody who can talk: a name for the plate, a face for the stage, and the
  # side they stand on.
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

    # `:npc` unless the file says otherwise, because most of a conversation is
    # somebody other than you.
    def side = SIDES.include?(@side) ? @side.to_sym : :npc

    # What a screen reader is told about the portrait. Empty by default: the
    # words are in the text box, and a described painting is noise on the way to
    # them.
    def alt = @alt ? Dialogue.render(@alt, name: name) : ""
  end
end
