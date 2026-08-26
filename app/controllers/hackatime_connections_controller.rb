# frozen_string_literal: true

# A second, optional OAuth handshake on top of an existing Hack Club Auth
# session. It never creates or identifies a user.
class HackatimeConnectionsController < ApplicationController
  include HackatimeProjects

  # The callback has to be able to land mid-onboarding: without the exemption
  # `require_onboarding!` would bounce it before the token was stored, and
  # connecting would silently do nothing.
  def onboarding_exempt? = true

  # The handshake is opened in a second tab, so this action is answering in a
  # tab the participant did not choose to be in, next to the one holding their
  # half-written submission. Rendering the app here would leave them with two
  # copies of it and no clue which to go back to, so the tab says it is done
  # and stops. The tab they came from swaps the picker in by itself: that is
  # what hackatime_watch_controller.js polls #status for.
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

  # Nothing to steer to from a tab that is about to be closed.
  def sidebar_links? = false
  def footer? = false
end
