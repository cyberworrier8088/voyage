# frozen_string_literal: true

# The profile form is a tab on the settings page; this path only takes its saves.
class ProfileSettingsController < ApplicationController
  def show
    redirect_to settings_path(tab: "profile")
  end

  def update
    current_user.assign_attributes(words_params)

    unless current_user.save
      return redirect_to settings_path(tab: "profile"),
                         alert: current_user.errors.full_messages.to_sentence.presence ||
                                "Failed to save."
    end

    redirect_to settings_path(tab: "profile"), notice: "Saved."
  end

  private

  def words_params
    params.fetch(:user, {}).permit(:tagline, :bio, :phone, :card_color, :profile_frame)
  end
end
