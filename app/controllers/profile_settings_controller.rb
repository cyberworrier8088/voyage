# frozen_string_literal: true

class ProfileSettingsController < ApplicationController
  include HackatimeProjects

  def show
    @available_hackatime_projects = available_hackatime_projects
  end

  def update
    current_user.assign_attributes(words_params)

    unless current_user.save
      return redirect_to profile_settings_path,
                         alert: current_user.errors.full_messages.to_sentence.presence ||
                                "Failed to save."
    end

    redirect_to profile_settings_path, notice: "Saved."
  end

  private

  def words_params
    params.fetch(:user, {}).permit(:tagline, :bio, :phone)
  end
end
