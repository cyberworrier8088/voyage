# frozen_string_literal: true

module Ui
  # `ysws_eligible` is refreshed from the provider's claim at every sign-in, so this
  # banner clears itself with no explicit dismiss action.
  class VerificationBannerComponent < BaseComponent
    def initialize(user:)
      @user = user
    end

    def render? = user.present? && user.onboarded? && !user.identity_verified?

    private

    attr_reader :user

    def verify_url = Rails.application.config.hack_club_auth.base_url

    def verify_host = URI(verify_url).host
  end
end
