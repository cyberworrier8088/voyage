# frozen_string_literal: true

module Ui
  class ToastComponent < BaseComponent
    TONES = {
      success: :check,
      alert: :exclamation,
      info: :star
    }.freeze

    def initialize(message, tone: :info, dismissible: true)
      @message = message
      @tone = TONES.key?(tone) ? tone : :info
      @dismissible = dismissible
    end

    private

    attr_reader :message, :tone

    def dismissible? = @dismissible

    def glyph = TONES.fetch(tone)
  end
end
