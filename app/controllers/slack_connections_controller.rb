# frozen_string_literal: true

# A user-scoped Slack token on top of an existing session, only ever used to set that member's own photo.
class SlackConnectionsController < ApplicationController
  def create
    auth = request.env["omniauth.auth"]
    return redirect_to(avatar_path, alert: "Slack didn't connect. Try again.") if auth.blank?

    token = auth.dig(:credentials, :token)
    return redirect_to(avatar_path, alert: "Slack didn't connect. Try again.") if token.blank?

    current_user.update!(slack_user_token: token)
    SlackPhotoJob.perform_later(user_id: current_user.id) if current_user.custom_avatar?

    redirect_to avatar_path, notice: current_user.custom_avatar? ? "Slack connected. Your photo is updating." : "Slack connected."
  end

  def destroy
    current_user.disconnect_slack_photo!
    redirect_to avatar_path, notice: "Slack disconnected."
  end
end
