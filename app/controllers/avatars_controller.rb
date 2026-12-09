# frozen_string_literal: true

# The maker is on the profile tab of the settings page; this path takes its saves.
class AvatarsController < ApplicationController
  # Both compose an image with libvips.
  throttle to: 20, within: 1.minute, only: %i[update export], by: -> { current_user.id }, with: -> { throttled_form }

  def update
    current_user.save_avatar!(avatar_params)
    push = params[:slack_photo].present? && current_user.slack_photo_connected?
    SlackPhotoJob.perform_later(user_id: current_user.id) if push

    redirect_to settings_path(tab: "profile"), notice: push ? "Avatar saved. Your Slack photo is updating." : "Avatar saved."
  rescue ActiveRecord::RecordInvalid => e
    reject_form(e.record.errors.full_messages.to_sentence.presence || "Failed to save.", settings_path(tab: "profile"))
  end

  # Downloads the picks as they stand in the form, saved or not.
  def export
    parts = Avatar.normalize(avatar_params, unlocked: current_user.unlocked_keys(:avatar_part))
    send_data Avatar.compose(parts, branded: true), filename: "voyage-avatar.png", type: "image/png",
                                                    disposition: "attachment"
  end

  def destroy
    current_user.remove_custom_avatar!
    redirect_to settings_path(tab: "profile"), notice: "Avatar removed."
  end

  private

  def avatar_params
    parts = params[:avatar]
    parts.is_a?(ActionController::Parameters) ? parts.permit(*Avatar.permitted_keys) : {}
  end
end
