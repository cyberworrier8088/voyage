# frozen_string_literal: true

module Ui
  class FlashComponent < BaseComponent
    TONES = {
      "notice" => :success,
      "success" => :success,
      "alert" => :alert,
      "error" => :alert
    }.freeze

    def initialize(flash)
      @messages = flash.to_h.select { |_, value| value.present? }
    end

    def render? = @messages.any?

    private

    attr_reader :messages

    def tone_for(key) = TONES.fetch(key.to_s, :info)
  end
end
