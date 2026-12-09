# frozen_string_literal: true

module Admin
  class SettingsController < BaseController
    SETTING_FIELDS = %w[default_hackatime_start_on program_ends_on locked_message submissions_locked circuit_coins_per_member circuit_threshold_seconds
                        project_checks_blocking map_weather map_cursors_enabled launch_stage].freeze

    def update
      setting = Setting.current

      if setting.update(settings_params)
        changes = AdminAction.diff(setting, SETTING_FIELDS)
        log(setting, "settings.updated", changes) if changes.any?
        redirect_to back_path, notice: "Settings saved."
      else
        redirect_to back_path, alert: setting.errors.full_messages.to_sentence.presence || "Couldn't save settings."
      end
    end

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

    def back_path = params[:return_to] == "circuits" ? admin_circuits_path : admin_config_path

    def settings_params
      permitted = params.expect(setting: [ :default_hackatime_start_on, :program_ends_on, :locked_message,
                                           :circuit_coins_per_member, :circuit_threshold_hours,
                                           :project_checks_blocking, :map_weather, :map_cursors_enabled,
                                           :launch_stage ])
      return permitted if current_user.super_admin? || !permitted.key?(:launch_stage)

      flash[:alert] = "Only a super admin can change the launch stage."
      permitted.except(:launch_stage)
    end
  end
end
