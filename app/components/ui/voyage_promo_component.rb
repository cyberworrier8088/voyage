# frozen_string_literal: true

module Ui
  class VoyagePromoComponent < BaseComponent
    def initialize(band: false)
      @band = band
    end

    def band? = @band
  end
end
