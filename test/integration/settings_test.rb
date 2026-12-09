# frozen_string_literal: true

require "test_helper"

class SettingsTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    sign_in_as(@user)
  end

  test "unticked optional categories are muted and the rest stay on" do
    patch settings_path, params: { notices: [ "", *(Notice::OPTIONAL_KEYS - %w[streak]) ] }

    assert_redirected_to settings_path(tab: "preferences")
    @user.reload
    assert_equal %w[streak], @user.muted_notices
    assert_not Notice.wanted?(@user, :streak)
    assert Notice.wanted?(@user, :circuit)
  end

  test "unticking everything still leaves required categories on" do
    patch settings_path, params: { notices: [ "" ] }

    @user.reload
    assert_equal Notice::OPTIONAL_KEYS.sort, @user.muted_notices.sort
    (Notice::KEYS - Notice::OPTIONAL_KEYS).each { |key| assert Notice.wanted?(@user, key) }
  end
end
