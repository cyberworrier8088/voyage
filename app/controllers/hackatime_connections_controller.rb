# frozen_string_literal: true

# A second, optional OAuth handshake on top of an existing Hack Club Auth
# session. It never creates or identifies a user.
class HackatimeConnectionsController < ApplicationController
  include HackatimeProjects

  # The callback has to be able to land mid-onboarding: without the exemption
  # `require_onboarding!` would bounce it before the token was stored, and
  # connecting would silently do nothing.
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

  # Polled by the form that opened the handshake in another tab. One boolean,
  # and nothing about the token itself.
  def status
    render json: { connected: current_user.hackatime_connected? }
  end

  # Nothing is selected: this only ever replaces the connect button, and
  # somebody who was not connected a moment ago has no links to preserve.
  def picker
    render partial: "projects/hackatime_picker",
           locals: { available: available_hackatime_projects, selected: [] }
  end

  def destroy
    current_user.disconnect_hackatime!
    redirect_to projects_path, notice: "Hackatime disconnected."
  end

  private

  # A single leading slash and nothing else: an origin is a string from the
  # wire, and one starting `//host` is an open redirect wearing a relative path.
  def came_from
    origin = request.env["omniauth.origin"].to_s

    origin.match?(%r{\A/(?!/)}) ? origin : projects_path
  end
end
