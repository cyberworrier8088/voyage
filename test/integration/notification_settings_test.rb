# frozen_string_literal: true

require "test_helper"

class NotificationSettingsTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    sign_in_as(@user)
  end

  test "the account panel draws a switch for every category the bot can send" do
    get overview_path

    Notice::CATALOGUE.each do |category|
      assert_select "input[type=checkbox][name='notices[]'][value=?]", category.key
    end
    assert_select "input[type=checkbox][name=slack_dms]"
  end

  test "the boxes are drawn in the state the account is actually in" do
    @user.keep_notices!([ "verdict" ])
    get overview_path

    assert_select "input[name='notices[]'][value=verdict][checked]"
    assert_select "input[name='notices[]'][value=streak][checked]", false
  end

  test "keeping only some categories mutes the rest" do
    patch notifications_path, params: { slack_dms: "1", notices: [ "verdict", "streak" ] }

    assert_equal Notice::KEYS - [ "verdict", "streak" ], @user.reload.muted_notices
    assert @user.slack_dms?
  end

  # An unchecked box submits nothing, so this is the case that only works
  # because of the hidden field beside the switch.
  test "turning the whole thing off reaches the server" do
    patch notifications_path, params: { slack_dms: "0", notices: Notice::KEYS }

    assert_not @user.reload.slack_dms?
  end

  test "unticking every category leaves nothing wanted" do
    patch notifications_path, params: { slack_dms: "1", notices: [ "" ] }

    assert_equal Notice::KEYS.sort, @user.reload.muted_notices.sort
    Notice::KEYS.each { |key| assert_not Notice.wanted?(@user.reload, key) }
  end

  test "a category nobody has heard of cannot be written into the column" do
    patch notifications_path, params: { slack_dms: "1", notices: [ "verdict", "nonsense" ] }

    assert_not_includes @user.reload.muted_notices, "nonsense"
  end

  test "signed out, there is nothing to change" do
    delete sign_out_path
    patch notifications_path, params: { slack_dms: "0" }

    assert_redirected_to root_path
    assert @user.reload.slack_dms?
  end
end
