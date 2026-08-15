# frozen_string_literal: true

# The two decisions a participant makes about their public page: what it is
# called, and whether it exists.
#
# Written from the form on the page itself, which is the only place either
# appears. A rename goes through `User#rename!` rather than `update`, because
# the old name has to keep resolving, and because a rename can fail (taken,
# reserved, malformed) and has to say why.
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

  # Back to the page the form is on, with the reason in the flash. Not a
  # re-render: the form is one panel on a page built from the ledger, and
  # rebuilding all of it to redraw one field is work nobody asked for.
  def redirect_back_with_error
    redirect_back fallback_location: overview_path,
                  alert: current_user.errors.full_messages.to_sentence.presence || "That did not save."
  end
end
