# frozen_string_literal: true

module Ui
  class ToastComponent < BaseComponent
    TONES = {
      success: :check,
      alert: :exclamation,
      info: :star
    }.freeze

    DELAYS = {
      success: 3000,
      alert: 6000,
      info: 3000
    }.freeze

    def initialize(message, tone: :info, dismissible: true, delay: nil)
      @message = message
      @tone = TONES.key?(tone) ? tone : :info
      @dismissible = dismissible
      @delay = delay
    end

    private

    attr_reader :message, :tone

    def dismissible? = @dismissible

    def delay = @delay || DELAYS.fetch(tone)

    def glyph = TONES.fetch(tone)
  end
end
