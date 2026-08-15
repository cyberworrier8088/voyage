# frozen_string_literal: true

# The one form behind the account panel's notification switches.
#
# Update-only and singular: there is one set of preferences and it is yours, so
# there is no id in the path and nothing to index.
class NotificationsController < ApplicationController
  def update
    current_user.update!(slack_dms: global_switch)
    current_user.keep_notices!(params[:notices])

    redirect_back fallback_location: overview_path, notice: "Saved."
  end

  private

  # An unchecked checkbox submits nothing, so the hidden field beside it is
  # what makes "off" reach the server at all. Cast rather than trusted: this is
  # a string from a form.
  def global_switch
    ActiveModel::Type::Boolean.new.cast(params[:slack_dms]) || false
  end
end
