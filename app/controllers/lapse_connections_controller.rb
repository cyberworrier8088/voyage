# frozen_string_literal: true

# Like Hackatime: a second, optional OAuth handshake on top of an existing session that never creates or
# identifies a user. Lapse hands out 30-day tokens and its refresh grant is not usable, so nothing is refreshed;
# an expired token means connecting again.
class LapseConnectionsController < ApplicationController
  include ConnectionResult

  def onboarding_exempt? = true

  def create
    auth = request.env["omniauth.auth"]
    return render(:create, status: :bad_request) if auth.blank?

    credentials = auth[:credentials] || {}
    info = auth[:info] || {}

    current_user.update!(
      lapse_user_id: auth.uid.presence,
      lapse_handle: info[:handle].presence,
      lapse_access_token: credentials[:token],
      lapse_token_expires_at: (Time.at(credentials[:expires_at]).utc if credentials[:expires_at])
    )

    finish_connection(true, "Lapse connected.")
  rescue ActiveRecord::RecordNotUnique
    finish_connection(false, "Lapse wasn't connected.", status: :unprocessable_content,
                      reason: "That Lapse account is already linked to another Voyage account.")
  rescue ActiveRecord::RecordInvalid => e
    Rails.logger.error("Lapse connect failed: #{e.message}")
    finish_connection(false, "Lapse wasn't connected. Try again.", status: :unprocessable_content)
  end

  def status
    render json: { connected: current_user.lapse_connected? }
  end

  def link
    render partial: "projects/lapse_link"
  end

  def destroy
    current_user.disconnect_lapse!
    redirect_to profile_settings_path, notice: "Lapse disconnected."
  end

  private

  def dock_links? = false
  def footer? = false
end
