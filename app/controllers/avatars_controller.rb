# frozen_string_literal: true

class AvatarsController < ApplicationController
  def show
    @parts = Avatar.normalize(current_user.avatar_parts.presence || Avatar::DEFAULT,
                              unlocked: current_user.unlocked_keys(:avatar_part))
  end

  def update
    current_user.save_avatar!(avatar_params)
    push = params[:slack_photo].present? && current_user.slack_photo_connected?
    SlackPhotoJob.perform_later(user_id: current_user.id) if push

    redirect_to profile_page, notice: push ? "Avatar saved. Your Slack photo is updating." : "Avatar saved."
  rescue ActiveRecord::RecordInvalid => e
    redirect_to avatar_path, alert: e.record.errors.full_messages.to_sentence.presence || "Failed to save."
  end

  # Downloads the picks as they stand in the form, saved or not.
  def export
    parts = Avatar.normalize(avatar_params, unlocked: current_user.unlocked_keys(:avatar_part))
    send_data Avatar.compose(parts, branded: true), filename: "voyage-avatar.png", type: "image/png",
                                                    disposition: "attachment"
  end

  def destroy
    current_user.remove_custom_avatar!
    redirect_to profile_page, notice: "Avatar removed."
  end

  private

  def avatar_params
    parts = params[:avatar]
    parts.is_a?(ActionController::Parameters) ? parts.permit(*Avatar::DEFAULT.keys) : {}
  end

  def profile_page
    current_user.username.present? ? profile_path(current_user.username) : overview_path
  end
end
