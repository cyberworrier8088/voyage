# frozen_string_literal: true

module Ui
  # The name is refreshed from the provider at every sign-in, so fixing it there clears this banner.
  class LastNameBannerComponent < BaseComponent
    def initialize(user:)
      @user = user
    end

    def render? = user.present? && user.onboarded? && user.last_name_incomplete?

    private

    attr_reader :user

    def profile_url = Rails.application.config.hack_club_auth.base_url

    def profile_host = URI(profile_url).host
  end
end
