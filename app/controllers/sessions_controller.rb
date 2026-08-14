# frozen_string_literal: true

class SessionsController < ApplicationController
  skip_before_action :require_authentication!, only: %i[passthru create failure]
  skip_before_action :verify_authenticity_token, only: %i[create failure]

  # Signing out has to work from inside the onboarding flow. Someone who does
  # not want to build a character right now needs a way out that is not
  # clearing their cookies.
  def onboarding_exempt? = true

  # OmniAuth's request-phase middleware intercepts POST /auth/:provider before
  # routing gets here. If we are executing, the middleware did not run, which
  # in practice means the provider is not configured.
  def passthru
    redirect_to root_path, alert: "#{params[:provider].to_s.titleize} sign-in is not configured on this server."
  end

  def create
    auth = request.env["omniauth.auth"]
    return failure if auth.blank?

    # Read before `sign_in`, never after: signing in calls `reset_session`,
    # which takes `return_to` down with it.
    destination = session[:return_to]
    user = User.from_omniauth(auth)
    sign_in(user)

    redirect_to(destination || after_sign_in_path(user),
                notice: "Welcome, #{user.display_name}.")
  rescue ArgumentError, ActiveRecord::RecordInvalid => e
    Rails.logger.error("Hack Club Auth callback failed: #{e.class}: #{e.message}")
    redirect_to root_path, alert: "We could not complete your sign-in. Please try again."
  end

  def destroy
    reset_session
    redirect_to root_path, notice: "Signed out."
  end

  # Read off `request.env` and not `params`: OmniAuth only fills the query
  # string when the failure travels through `OmniAuth::FailureEndpoint`, and
  # `on_failure` in the initializer calls this action directly. The env keys
  # are set either way.
  def failure
    reason = request.env["omniauth.error.type"].presence || params[:message]
    strategy = request.env["omniauth.error.strategy"]&.name || params[:strategy]
    Rails.logger.warn("OmniAuth failure: #{reason} (#{strategy}) — #{request.env['omniauth.error']&.message}")

    redirect_to root_path, alert: FAILURE_MESSAGES.fetch(reason.to_s, FAILURE_MESSAGES.default)
  end

  # Fixed copy, chosen by OmniAuth's own error key. The provider's error text is
  # attacker-influenced and never rendered; the key is from a closed vocabulary.
  #
  # `csrf_detected` earns the longest one: the usual cause is not an attack but
  # a session cookie minted on a different origin. See lib/canonical_host.rb.
  FAILURE_MESSAGES = Hash.new("Sign-in failed. Please try again.").merge(
    "access_denied" => "Sign-in was cancelled. Nothing was shared with us.",
    "csrf_detected" => "Your sign-in could not be matched to this browser session. " \
                       "Check that you are on #{Rails.application.config.app_url}, " \
                       "make sure cookies are enabled, and try again.",
    "invalid_scope" => "This app is asking Hack Club Auth for something it is not " \
                       "registered for. That is our bug, not yours — please report it.",
    "timeout" => "Hack Club Auth did not answer in time. Please try again.",
    "failed_to_connect" => "We could not reach Hack Club Auth. Please try again shortly."
  ).freeze

  private

  # Only the fallback: a visitor bounced off a deep link still goes where they
  # were headed, because `create` reads `session[:return_to]` first.
  def after_sign_in_path(user)
    user.onboarded? ? overview_path : onboarding_path(Onboarding::FIRST_STEP)
  end
end
