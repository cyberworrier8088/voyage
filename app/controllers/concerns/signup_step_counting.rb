# frozen_string_literal: true

module SignupStepCounting
  extend ActiveSupport::Concern

  SESSION_KEY = :signup_steps

  private

  # The session remembers which steps this browser was counted for, so a reload doesn't count twice.
  def count_signup_step(key)
    return if signed_in?

    counted = Array(session[SESSION_KEY])
    return if counted.include?(key)

    SignupStepCount.increment!(key, utm_source: session[UtmTracking::SESSION_KEY].to_h["utm_source"])
    session[SESSION_KEY] = counted + [ key ]
  end
end
