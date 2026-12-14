# frozen_string_literal: true

class ApiKeysController < ApplicationController
  throttle to: 10, within: 1.hour, only: :create, by: -> { current_user.id },
           with: -> { redirect_to settings_path, alert: "You've created too many keys. Try again in an hour." }

  def create
    flash[:api_key] = current_user.regenerate_api_key!
    redirect_to settings_path
  end

  def destroy
    current_user.revoke_api_key!
    redirect_to settings_path, notice: "API key revoked."
  end
end
