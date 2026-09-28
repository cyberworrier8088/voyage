# frozen_string_literal: true

module Ui
  class HackatimeBanBannerComponent < BaseComponent
    def initialize(user:)
      @user = user
    end

    def render? = user.present? && user.hackatime_restricted?

    private

    attr_reader :user
  end
end
