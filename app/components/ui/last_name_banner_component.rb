# frozen_string_literal: true

module Ui
  # Site-wide strip for a user whose Hack Club Auth profile has a one-letter
  # last name. The button opens a dialog explaining why the full name is
  # needed. Same lifecycle as the verification banner: the name is refreshed
  # from the provider at every sign-in, so fixing it there clears this.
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
