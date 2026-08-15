# frozen_string_literal: true

# The two decisions a participant makes about their public page: what it is
# called, and whether it exists.
#
# Separate from NotificationsController because these two write through
# `rename!`, which keeps the old name resolving, and because a failed rename
# has to say why. A muted category cannot fail.
class ProfileSettingsController < ApplicationController
  def update
    current_user.profile_public = public_switch

    if renaming?
      return redirect_back_with_error unless current_user.rename!(params[:username])
    elsif !current_user.save
      return redirect_back_with_error
    end

    redirect_back fallback_location: overview_path, notice: "Saved."
  end

  private

  def renaming?
    params.key?(:username) && Usernames.normalize(params[:username]) != current_user.username
  end

  # An unchecked checkbox submits nothing, so the hidden field beside it is
  # what makes "off" reach the server at all.
  def public_switch
    ActiveModel::Type::Boolean.new.cast(params[:profile_public]) || false
  end

  # The account panel is a panel and not a page, so there is nowhere to render
  # errors into. They ride back on the flash instead, which the panel is
  # already sitting on top of.
  def redirect_back_with_error
    redirect_back fallback_location: overview_path,
                  alert: current_user.errors.full_messages.to_sentence.presence || "That did not save."
  end
end
