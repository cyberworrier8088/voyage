# frozen_string_literal: true

# A second, optional OAuth handshake on top of an existing session; it never creates or identifies a user.
class HackatimeConnectionsController < ApplicationController
  include HackatimeProjects
  include ConnectionResult

  NOT_CONNECTED = "Hackatime wasn't connected. Try again."
  OTHER_ACCOUNT = "That isn't the Hackatime account on your profile. Sign into the linked one, or ask an admin to change it."

  # Exempt so the callback can land mid-onboarding, otherwise require_onboarding! would bounce it first.
  def onboarding_exempt? = true

  # Reconnecting is how a banned account picks up a lifted ban once its old token is gone.
  def hackatime_restriction_exempt? = action_name == "create"

  def create
    auth = request.env["omniauth.auth"]
    return render(:create, status: :bad_request) if auth.blank?

    credentials = auth[:credentials] || {}
    info = auth[:info] || {}

    if current_user.hackatime_user_id.present? && auth.uid.to_s != current_user.hackatime_user_id
      return finish_connection(false, NOT_CONNECTED, status: :unprocessable_content, reason: OTHER_ACCOUNT)
    end

    current_user.update!(
      hackatime_user_id: auth.uid.presence,
      hackatime_access_token: credentials[:token],
      hackatime_refresh_token: credentials[:refresh_token],
      hackatime_token_expires_at: (Time.at(credentials[:expires_at]).utc if credentials[:expires_at]),
      hackatime_username: info[:github_username].presence,
      hackatime_connected_at: current_user.hackatime_connected_at || Time.current
    )
    current_user.record_hackatime_trust!(info.dig(:trust_factor, :trust_level))
    current_user.release_hackatime_holds!

    finish_connection(true, "Hackatime connected.")
  rescue ActiveRecord::RecordNotUnique
    finish_connection(false, NOT_CONNECTED, status: :unprocessable_content,
                      reason: "That Hackatime account is already linked to another Voyage account.")
  rescue ActiveRecord::RecordInvalid => e
    Rails.logger.error("Hackatime connect failed: #{e.message}")
    finish_connection(false, NOT_CONNECTED, status: :unprocessable_content)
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

  def dock_links? = false
  def footer? = false
end
