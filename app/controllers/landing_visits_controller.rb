# frozen_string_literal: true

# Posted by the landing page's script, so visitors that don't run scripts aren't counted.
class LandingVisitsController < ApplicationController
  include SignupStepCounting

  skip_before_action :require_authentication!, :require_launch!, :require_hackatime_standing!, :require_onboarding!
  throttle to: 10, within: 1.minute, by: -> { request.remote_ip }, with: -> { head :too_many_requests }

  def create
    count_signup_step("landing_viewed")
    head :no_content
  end
end
