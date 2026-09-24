# frozen_string_literal: true

module Dialogue
  class Choice
    def initialize(data, bindings)
      @data = data
      @bindings = bindings
    end

    def say = render(:say)
    def reply = render(:reply)
    def field = @data[:field]
    def value = @data[:value]
    def submit = @data[:submit]
    # Seconds after the menu opens before this answer is offered.
    def after = @data[:after]

    private

    def render(key)
      Dialogue.render(@data[key], @bindings) if @data[key]
    end
  end
end
