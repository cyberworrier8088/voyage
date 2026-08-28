# frozen_string_literal: true

class SessionsController < ApplicationController
  skip_before_action :require_authentication!, only: %i[passthru create failure]
  skip_before_action :verify_authenticity_token, only: %i[create failure]

  # Generous limit: a shared network (club, school, hackathon venue) is one
  # IP with a room full of people behind it.
  throttle to: 60, within: 1.minute, only: %i[create],
           with: -> { redirect_to root_path, alert: "Too many sign-in attempts. Try again in a minute." }

  # Sign-out must work from inside the onboarding flow too.
  def onboarding_exempt? = true

  # Reachable only when OmniAuth's request-phase middleware didn't intercept
  # POST /auth/:provider first — in practice, provider not configured.
  def passthru
    redirect_to root_path, alert: "#{params[:provider].to_s.titleize} sign-in is not configured on this server."
  end

  def create
    auth = request.env["omniauth.auth"]
    return failure if auth.blank?

    # Must read before sign_in: it calls reset_session, wiping both of these.
    destination = session[:return_to]
    applicant = session[Onboarding::Applicant::KEY]
    user = User.from_omniauth(auth)
    sign_in(user)
    session[Onboarding::Applicant::KEY] = applicant if applicant.present?
    Onboarding::Applicant.apply(session, user)

    redirect_to(destination || after_sign_in_path(user),
                notice: "Welcome, #{user.display_name}.")
  rescue ArgumentError, ActiveRecord::RecordInvalid => e
    Rails.logger.error("Hack Club Auth callback failed: #{e.class}: #{e.message}")
    redirect_to root_path, alert: "Sign-in failed. Try again."
  end

  def destroy
    reset_session
    redirect_to root_path, notice: "Signed out."
  end

  # Reads request.env, not params: `on_failure` in the initializer calls
  # this action directly, bypassing OmniAuth::FailureEndpoint's query string.
  def failure
    reason = request.env["omniauth.error.type"].presence || params[:message]
    strategy = request.env["omniauth.error.strategy"]&.name || params[:strategy]
    Rails.logger.warn("OmniAuth failure: #{reason} (#{strategy}): #{request.env['omniauth.error']&.message}")

    redirect_to root_path, alert: FAILURE_MESSAGES.fetch(reason.to_s, FAILURE_MESSAGES.default)
  end

  # Fixed copy keyed on OmniAuth's error type; the provider's raw error text
  # is attacker-influenced and never rendered. `csrf_detected` is usually a
  # session cookie minted on a different origin — see lib/canonical_host.rb.
  FAILURE_MESSAGES = Hash.new("Sign-in failed. Please try again.").merge(
    "access_denied" => "Sign-in was cancelled. Nothing was shared with us.",
    "csrf_detected" => "Your sign-in could not be matched to this browser session. " \
                       "Check that you are on #{Rails.application.config.app_url}, " \
                       "make sure cookies are enabled, and try again.",
    "invalid_scope" => "This app is asking Hack Club Auth for something it is not " \
                       "registered for. That is our bug, not yours. Please report it.",
    "timeout" => "Hack Club Auth did not answer in time. Please try again.",
    "failed_to_connect" => "We could not reach Hack Club Auth. Please try again shortly."
  ).freeze

  private

  # Fallback only — create reads session[:return_to] first.
  def after_sign_in_path(user)
    user.onboarded? ? overview_path : onboarding_path(user.onboarding_step)
  end
end
