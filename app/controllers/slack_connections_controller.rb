# frozen_string_literal: true

# A user-scoped Slack token on top of an existing session, only ever used to set that member's own photo.
class SlackConnectionsController < ApplicationController
  def create
    auth = request.env["omniauth.auth"]
    return redirect_to(settings_path(tab: "profile"), alert: "Slack didn't connect. Try again.") if auth.blank?

    token = auth.dig(:credentials, :token)
    return redirect_to(settings_path(tab: "profile"), alert: "Slack didn't connect. Try again.") if token.blank?
    if current_user.slack_id.present? && auth.uid.present? && auth.uid != current_user.slack_id
      return redirect_to(settings_path(tab: "profile"), alert: "That Slack account isn't the one on your profile. Sign into Slack as yourself and try again.")
    end

    current_user.update!(slack_user_token: token)
    SlackPhotoJob.perform_later(user_id: current_user.id) if current_user.custom_avatar?

    redirect_to settings_path(tab: "profile"), notice: current_user.custom_avatar? ? "Slack connected. Your photo is updating." : "Slack connected."
  end

  def destroy
    token = current_user.slack_user_token
    current_user.disconnect_slack_photo!
    revoke(token) if token.present?
    redirect_to settings_path(tab: "profile"), notice: "Slack disconnected."
  end

  private

  # Best effort: the token is already gone locally, and a token Slack no longer knows has nothing to revoke.
  def revoke(token)
    Slack::Client.new(token: token).revoke
  rescue Slack::Client::Error => e
    Rails.logger.warn("[slack] revoke for user #{current_user.id} failed: #{e.message}")
  end
end
