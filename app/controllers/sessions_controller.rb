# frozen_string_literal: true

class SessionsController < ApplicationController
  skip_before_action :require_authentication!, only: %i[passthru create failure]
  skip_before_action :verify_authenticity_token, only: %i[create failure]

  # OmniAuth's request-phase middleware intercepts POST /auth/:provider before
  # routing gets here. If we are executing, the middleware did not run — which
  # in practice means the provider is not configured.
  def passthru
    redirect_to root_path, alert: "#{params[:provider].to_s.titleize} sign-in is not configured on this server."
  end

  def create
    auth = request.env["omniauth.auth"]
    return failure if auth.blank?

    user = User.from_omniauth(auth)
    sign_in(user)

    redirect_to(session.delete(:return_to) || projects_path,
                notice: "Welcome, #{user.display_name}.")
  rescue ArgumentError, ActiveRecord::RecordInvalid => e
    Rails.logger.error("Hack Club Auth callback failed: #{e.class}: #{e.message}")
    redirect_to root_path, alert: "We could not complete your sign-in. Please try again."
  end

  def destroy
    reset_session
    redirect_to root_path, notice: "Signed out."
  end

  def failure
    # `params[:message]` is provider-controlled; never interpolate it into the
    # page. Log it, show the user something fixed.
    Rails.logger.warn("OmniAuth failure: #{params[:message]} (#{params[:strategy]})")
    redirect_to root_path, alert: "Sign-in failed or was cancelled."
  end
end
