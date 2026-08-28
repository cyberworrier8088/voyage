# frozen_string_literal: true

# Whether a participant's public page is visible, plus its tagline/bio/phone.
# Usernames aren't editable here — they're assigned by AssignUsernameJob and
# only staff can change one, via Admin::UsersController.
class ProfileSettingsController < ApplicationController
  include HackatimeProjects

  def show
    @available_hackatime_projects = available_hackatime_projects
  end

  def update
    current_user.profile_public = public_switch
    current_user.assign_attributes(words_params)

    unless current_user.save
      return redirect_to profile_settings_path,
                         alert: current_user.errors.full_messages.to_sentence.presence ||
                                "That did not save."
    end

    redirect_to profile_settings_path, notice: "Saved."
  end

  private

  def words_params
    params.fetch(:user, {}).permit(:tagline, :bio, :phone)
  end

  # An unchecked checkbox submits nothing, so the hidden field beside it is
  # what makes "off" reach the server at all.
  def public_switch
    ActiveModel::Type::Boolean.new.cast(params[:profile_public]) || false
  end
end
