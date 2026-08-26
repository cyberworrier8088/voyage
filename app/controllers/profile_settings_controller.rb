# frozen_string_literal: true

# The one decision a participant makes about their public page: whether it
# exists.
#
# Not the address. A username is handed out by AssignUsernameJob and is the
# only string in this app a stranger types into an address bar, so letting it
# be edited means every page somebody has shared can stop answering on the name
# they shared. Staff can still force one through Admin::UsersController, which
# is where a name that has to change belongs: rarely, by somebody accountable,
# with the reason written down.
#
# A page of its own rather than a panel on the profile, because the switch
# hides the page it would be drawn on.
class ProfileSettingsController < ApplicationController
  include HackatimeProjects

  def show
    # The Hackatime connection is managed here rather than on the submissions
    # list, where it was a box above the work that most people had already
    # dealt with once and never touched again.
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

  # The two pieces of writing on the page, and the phone number for the
  # shipping panel. Nothing else about the character is editable here: the
  # name, the guild and the class were dealt at onboarding and are what a
  # stranger recognises the page by.
  def words_params
    params.fetch(:user, {}).permit(:tagline, :bio, :phone)
  end

  # An unchecked checkbox submits nothing, so the hidden field beside it is
  # what makes "off" reach the server at all.
  def public_switch
    ActiveModel::Type::Boolean.new.cast(params[:profile_public]) || false
  end
end
