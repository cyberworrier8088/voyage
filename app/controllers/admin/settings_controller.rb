# frozen_string_literal: true

module Admin
  class SettingsController < BaseController
    def update
      if Setting.current.update(settings_params)
        redirect_to admin_root_path, notice: "Settings saved."
      else
        redirect_to admin_root_path, alert: "Could not save settings."
      end
    end

    def lock
      Setting.lock!(params[:locked_message])
      redirect_to admin_root_path, notice: "Submissions locked."
    end

    def unlock
      Setting.unlock!
      redirect_to admin_root_path, notice: "Submissions unlocked."
    end

    private

    def settings_params
      params.expect(setting: [ :default_hackatime_start_on, :locked_message, :patch_notes ])
    end
  end
end
