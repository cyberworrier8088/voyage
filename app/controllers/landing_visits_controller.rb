# frozen_string_literal: true

# Posted by the landing page's script, so visitors that don't run scripts aren't counted.
class LandingVisitsController < ApplicationController
  include SignupStepCounting

  skip_before_action :require_authentication!, :require_launch!, :require_hackatime_standing!, :require_onboarding!
  # The session already stops double counting, and many visitors can share one address behind a proxy.
  throttle to: 300, within: 1.minute, with: -> { head :too_many_requests }

  def create
    count_signup_step("landing_viewed")
    head :no_content
  end
end
