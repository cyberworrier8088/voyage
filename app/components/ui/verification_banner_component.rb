# frozen_string_literal: true

module Ui
  # Site-wide strip warning an unverified user that they can't submit until
  # Hack Club Auth's identity check has confirmed they're an eligible teen.
  # Goes away on its own: `ysws_eligible` is refreshed from the provider's
  # claim at every sign-in.
  class VerificationBannerComponent < BaseComponent
    def initialize(user:)
      @user = user
    end

    # Onboarding gets no banner: those pages are a guided flow with their own
    # chrome, and the person can't act on the warning mid-step anyway.
    def render? = user.present? && user.onboarded? && !user.identity_verified?

    private

    attr_reader :user

    def verify_url = Rails.application.config.hack_club_auth.base_url

    def verify_host = URI(verify_url).host
  end
end
