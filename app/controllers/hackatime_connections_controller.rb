# frozen_string_literal: true

# A second, optional OAuth handshake on top of an existing Hack Club Auth
# session. It never creates or identifies a user.
class HackatimeConnectionsController < ApplicationController
  include HackatimeProjects

  # Exempt so the callback can land mid-onboarding — otherwise
  # require_onboarding! would bounce it before the token is stored.
  def onboarding_exempt? = true

  # Runs in the popup tab opened for the handshake, not the tab with the
  # in-progress submission. Renders a "done, close this tab" response rather
  # than the app; the original tab picks up the change by polling #status
  # (see hackatime_watch_controller.js).
  def create
    auth = request.env["omniauth.auth"]
    return render(:create, status: :bad_request) if auth.blank?

    credentials = auth[:credentials] || {}
    info = auth[:info] || {}

    current_user.update!(
      hackatime_user_id: auth.uid.presence,
      hackatime_access_token: credentials[:token],
      hackatime_refresh_token: credentials[:refresh_token],
      hackatime_token_expires_at: (Time.at(credentials[:expires_at]).utc if credentials[:expires_at]),
      hackatime_username: info[:github_username].presence
    )

    @connected = true
    render :create
  rescue ActiveRecord::RecordInvalid => e
    Rails.logger.error("Hackatime connect failed: #{e.message}")
    render :create, status: :unprocessable_content
  end

  def status
    render json: { connected: current_user.hackatime_connected? }
  end

  def picker
    render partial: "projects/hackatime_picker",
           locals: { available: available_hackatime_projects, selected: [] }
  end

  def destroy
    current_user.disconnect_hackatime!
    redirect_to projects_path, notice: "Hackatime disconnected."
  end

  private

  def sidebar_links? = false
  def footer? = false
end
