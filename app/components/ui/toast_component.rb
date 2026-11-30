# frozen_string_literal: true

module Ui
  class ToastComponent < BaseComponent
    TONES = {
      success: :check,
      alert: :exclamation,
      info: :info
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

    # A dismissible error stays until it is dismissed, so nobody has to read it against a timer.
    def delay = @delay || (tone == :alert && dismissible? ? 0 : DELAYS.fetch(tone))

    def glyph = TONES.fetch(tone)
  end
end
