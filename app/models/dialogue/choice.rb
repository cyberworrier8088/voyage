# frozen_string_literal: true

module Dialogue
  # One thing you can say back. `say` is the line itself, `reply` is what it is
  # answered with, and `field`/`value` let an answer fill in the part of the form
  # it has just answered — which you can still change afterwards.
  class Choice
    def initialize(data, bindings)
      @data = data
      @bindings = bindings
    end

    def say = render(:say)
    def reply = render(:reply)
    def field = @data[:field]
    def value = @data[:value]

    private

    def render(key)
      Dialogue.render(@data[key], @bindings) if @data[key]
    end
  end
end
