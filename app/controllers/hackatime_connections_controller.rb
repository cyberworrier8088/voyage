# frozen_string_literal: true

# Connecting Hackatime is a second, optional OAuth handshake layered on top of
# an existing Hack Club Auth session. It never creates or identifies a user.
class HackatimeConnectionsController < ApplicationController
  # The submission form offers this handshake, and that form is the last step of
  # onboarding, so the callback has to be able to land mid-flow. Without the
  # exemption `require_onboarding!` would bounce the callback before the token
  # was ever stored, and connecting would silently do nothing.
  #
  # These actions still redirect to `projects_path` afterwards; for someone
  # mid-flow that is bounced straight back to the step they were on, which is
  # where they wanted to be.
  def onboarding_exempt? = true

  def create
    auth = request.env["omniauth.auth"]
    return redirect_to(projects_path, alert: "Could not connect Hackatime.") if auth.blank?

    credentials = auth[:credentials] || {}
    info = auth[:info] || {}

    current_user.update!(
      hackatime_user_id: auth.uid.presence,
      hackatime_access_token: credentials[:token],
      hackatime_refresh_token: credentials[:refresh_token],
      hackatime_token_expires_at: (Time.at(credentials[:expires_at]).utc if credentials[:expires_at]),
      hackatime_username: info[:github_username].presence
    )

    redirect_to came_from, notice: "Hackatime connected."
  rescue ActiveRecord::RecordInvalid => e
    Rails.logger.error("Hackatime connect failed: #{e.message}")
    redirect_to came_from, alert: "Could not connect Hackatime."
  end

  def destroy
    current_user.disconnect_hackatime!
    redirect_to projects_path, notice: "Hackatime disconnected."
  end

  private

  # The page that sent them, when the form said so. A single leading slash and
  # nothing else: an origin is a string from the wire, and one that starts
  # `//host` or `https://host` is an open redirect wearing a relative path.
  def came_from
    origin = request.env["omniauth.origin"].to_s

    origin.match?(%r{\A/(?!/)}) ? origin : projects_path
  end
end
