# frozen_string_literal: true

require "test_helper"

class AdminSettingsAuditTest < ActionDispatch::IntegrationTest
  include ActionCable::TestHelper
  test "closing and reopening the round is trailed" do
    admin = create_user(admin: true)
    sign_in_as(admin)

    post lock_admin_settings_path, params: { locked_message: "Round over." }

    assert_equal "settings.locked", AdminAction.last.action
    assert_equal admin, AdminAction.last.actor

    post unlock_admin_settings_path

    assert_equal "settings.unlocked", AdminAction.last.action
  end

  test "changing the program-wide start date is trailed with the old value" do
    sign_in_as(create_user(admin: true))
    Setting.current.update!(default_hackatime_start_on: Date.new(2026, 1, 1))

    patch admin_settings_path, params: { setting: { default_hackatime_start_on: "2026-06-01" } }

    entry = AdminAction.where(action: "settings.updated").last

    assert_equal({ "from" => "2026-01-01", "to" => "2026-06-01" },
                 entry.details["default_hackatime_start_on"])
  end

  test "the weather still saves when the live broadcast fails" do
    sign_in_as(create_user(admin: true))
    original = MapWeatherChannel.method(:broadcast_current)
    MapWeatherChannel.define_singleton_method(:broadcast_current) { raise Redis::CannotConnectError }

    patch admin_settings_path, params: { setting: { map_weather: "storm" } }

    assert_redirected_to admin_config_path
    assert_equal "storm", Setting.current.map_weather
  ensure
    MapWeatherChannel.define_singleton_method(:broadcast_current, original)
  end

  test "switching map cursors off is saved, trailed and sent to open maps" do
    sign_in_as(create_user(admin: true))

    assert_broadcast_on(MapCursorsChannel::SWITCH_STREAM, { "type" => "off" }) do
      patch admin_settings_path, params: { setting: { map_cursors_enabled: "0" } }
    end

    assert_not Setting.current.map_cursors_enabled
    assert_equal({ "from" => "true", "to" => "false" },
                 AdminAction.where(action: "settings.updated").last.details["map_cursors_enabled"])
  end

  test "a settings save that changes nothing leaves no entry" do
    sign_in_as(create_user(admin: true))

    assert_no_difference "AdminAction.where(action: 'settings.updated').count" do
      patch admin_settings_path, params: { setting: { locked_message: Setting.current.locked_message.to_s } }
    end
  end
end
