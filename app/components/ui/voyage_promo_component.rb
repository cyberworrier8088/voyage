# frozen_string_literal: true

module Ui
  class VoyagePromoComponent < BaseComponent
    def initialize(signed_in:)
      @signed_in = signed_in
    end

    def render? = !@signed_in
  end
end
