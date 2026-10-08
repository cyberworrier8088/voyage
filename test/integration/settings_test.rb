# frozen_string_literal: true

require "test_helper"

class SettingsTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user
    sign_in_as(@user)
  end

  test "only optional DM categories get a switch, and they start on" do
    get settings_path

    assert_response :success
    assert_select "input[name=slack_dms]", count: 0
    assert_select "input[name='notices[]'][type=checkbox]", count: Notice::OPTIONAL_KEYS.size
    Notice::OPTIONAL_KEYS.each { |key| assert_select "input#notice-#{key}[checked]" }
    save_body("settings_default")
  end

  test "unticked optional categories are muted and the rest stay on" do
    patch settings_path, params: { notices: [ "", *(Notice::OPTIONAL_KEYS - %w[streak]) ] }

    assert_redirected_to settings_path(tab: "preferences")
    @user.reload
    assert_equal %w[streak], @user.muted_notices
    assert_not Notice.wanted?(@user, :streak)
    assert Notice.wanted?(@user, :devlog)
  end

  test "unticking everything still leaves required categories and DMs on" do
    patch settings_path, params: { slack_dms: "0", notices: [ "" ] }

    @user.reload
    assert @user.slack_dms?
    assert_equal Notice::OPTIONAL_KEYS.sort, @user.muted_notices.sort
    (Notice::KEYS - Notice::OPTIONAL_KEYS).each { |key| assert Notice.wanted?(@user, key) }
  end

  test "the menu keeps only sound and links to the full page" do
    get overview_path

    assert_select ".menu-panel[data-panel=settings]" do
      assert_select "input#setting-sound"
      assert_select "input#setting-typing", count: 0
      assert_select "a[href=?]", settings_path
    end
  end

  private

  def save_body(name)
    dir = Rails.root.join("tmp/screenshots")
    FileUtils.mkdir_p(dir)
    File.write(dir.join("#{name}.html"), response.body)
  end
end
