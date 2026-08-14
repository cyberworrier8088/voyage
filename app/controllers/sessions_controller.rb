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

    # Read before `sign_in`, never after: signing in rotates the session id with
    # `reset_session`, which takes `return_to` down with it. Reading it on the
    # far side always found nil, so a visitor bounced off a deep link was
    # always dropped on their submissions instead of the page they asked for.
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

  # Why the reason is read off `request.env` and not `params`: OmniAuth only
  # puts `message` and `strategy` in the query string when the failure travels
  # through `OmniAuth::FailureEndpoint`. We bypass that endpoint — `on_failure`
  # in the initializer calls this action directly — so `params[:message]` is
  # always blank, and the log line dutifully recorded "OmniAuth failure:  ()"
  # for every failure there has ever been. `omniauth.error.type` is set on the
  # env either way.
  def failure
    reason = request.env["omniauth.error.type"].presence || params[:message]
    strategy = request.env["omniauth.error.strategy"]&.name || params[:strategy]
    Rails.logger.warn("OmniAuth failure: #{reason} (#{strategy}) — #{request.env['omniauth.error']&.message}")

    redirect_to root_path, alert: FAILURE_MESSAGES.fetch(reason.to_s, FAILURE_MESSAGES.default)
  end

  # Fixed copy, chosen by OmniAuth's own error key. The provider's error text is
  # never rendered — it is attacker-influenced — but the key is ours, from a
  # closed vocabulary, so it can pick between messages that actually help.
  #
  # `csrf_detected` earns the longest one. It means the callback arrived without
  # the state the request phase stored, and the overwhelmingly common cause is
  # not an attack: it is the session cookie having been minted on a different
  # origin, or having been cleared mid-handshake. Told "Sign-in failed or was
  # cancelled", nobody would ever guess that. See lib/canonical_host.rb, which
  # removes the usual cause outright.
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

  # A new account has not built a character yet, so it goes to the workshop
  # rather than to a home screen it has not earned. `Onboarding` owns that
  # decision so the callback does not have to know the shape of the flow.
  #
  # Everyone else lands on the overworld. It used to be the submissions list,
  # which was the right answer back when `/` was the gate for signed-in
  # visitors too and the overview had no address to send anyone to — but
  # dropping somebody straight into a filing cabinet is not how you come back
  # to a game. You come back to the map, and walk to the cabinet if that is
  # what you wanted.
  #
  # This is only the fallback. A visitor bounced off a deep link still goes
  # where they were headed: `create` reads `session[:return_to]` first.
  def after_sign_in_path(user)
    user.onboarded? ? overview_path : onboarding_path(Onboarding::FIRST_STEP)
  end
end
