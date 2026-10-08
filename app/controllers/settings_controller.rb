# frozen_string_literal: true

class SettingsController < ApplicationController
  TABS = %w[profile preferences].freeze

  def show
    @tab = params[:tab].presence_in(TABS) || TABS.first
  end

  def update
    current_user.keep_notices!(params.permit(notices: [])[:notices])

    redirect_to settings_path(tab: "preferences"), notice: "Saved."
  end
end
