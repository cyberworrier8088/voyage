# frozen_string_literal: true

module Admin
  class SettingsController < BaseController
    # Trailed here rather than in a Setting callback: there is one settings row
    # and it is written by exactly these three actions, so a model callback
    # would buy nothing and would have to work out which of them it was in.
    SETTING_FIELDS = %w[default_hackatime_start_on program_ends_on locked_message patch_notes
                        submissions_locked].freeze

    def update
      setting = Setting.current

      if setting.update(settings_params)
        # Only when something moved. A form saved twice is one change, and a
        # log full of no-ops is a log nobody reads.
        changes = AdminAction.diff(setting, SETTING_FIELDS)
        log(setting, "settings.updated", changes) if changes.any?
        redirect_to admin_config_path, notice: "Settings saved."
      else
        redirect_to admin_config_path, alert: "Could not save settings."
      end
    end

    # The two with the widest blast radius in the app: closing the round stops
    # every participant from handing anything in.
    def lock
      Setting.lock!(params[:locked_message])
      log(Setting.current, "settings.locked")
      redirect_to admin_config_path, notice: "Submissions locked."
    end

    def unlock
      Setting.unlock!
      log(Setting.current, "settings.unlocked")
      redirect_to admin_config_path, notice: "Submissions unlocked."
    end

    private

    def log(setting, action, changes = {})
      AdminAction.record(actor: current_user, target: setting, action: action, changes: changes)
    end

    def settings_params
      params.expect(setting: [ :default_hackatime_start_on, :program_ends_on, :locked_message,
                               :patch_notes ])
    end
  end
end
