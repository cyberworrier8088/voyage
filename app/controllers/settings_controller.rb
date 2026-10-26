# frozen_string_literal: true

class SettingsController < ApplicationController
  TABS = %w[profile preferences].freeze

  def show
    @tab = params[:tab].presence_in(TABS) || TABS.first
    @avatar_parts = Avatar.normalize(current_user.avatar_parts.presence || Avatar::DEFAULT,
                                     unlocked: current_user.unlocked_keys(:avatar_part))
  end

  def update
    current_user.keep_notices!(params.permit(notices: [])[:notices])

    redirect_to settings_path(tab: "preferences"), notice: "Saved."
  end
end
