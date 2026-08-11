# frozen_string_literal: true

# Connecting Hackatime is a second, optional OAuth handshake layered on top of
# an existing Hack Club Auth session — it never creates or identifies a user.
class HackatimeConnectionsController < ApplicationController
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

    redirect_to projects_path, notice: "Hackatime connected."
  rescue ActiveRecord::RecordInvalid => e
    Rails.logger.error("Hackatime connect failed: #{e.message}")
    redirect_to projects_path, alert: "Could not connect Hackatime."
  end

  def destroy
    current_user.disconnect_hackatime!
    redirect_to projects_path, notice: "Hackatime disconnected."
  end
end
