# frozen_string_literal: true

class SettingsController < ApplicationController
  def show; end

  def update
    current_user.keep_notices!(params.permit(notices: [])[:notices])

    redirect_to settings_path, notice: "Saved."
  end
end
