# frozen_string_literal: true

require "test_helper"

class ProfileSettingsTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(username: "bramric")
    sign_in_as(@user)
  end

  test "a username parameter is ignored, however it arrives" do
    patch profile_settings_path, params: { username: "corr" }

    assert_equal "bramric", @user.reload.username
    assert_empty @user.former_usernames
  end

  test "the profile form is a tab on the settings page, with no way to hide the page" do
    get profile_settings_path

    assert_redirected_to settings_path(tab: "profile")
    follow_redirect!

    assert_select "[role=tab][aria-selected=true]", text: "Profile"
    assert_select "#settings-panel-profile form[action=?]", profile_settings_path
    assert_select "#settings-panel-preferences[hidden] form[action=?]", settings_path
    assert_select "input[name=profile_public]", count: 0
    assert_select "main", text: /Visibility/, count: 0
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/settings_profile_tab.html"), response.body)
  end

  test "saving the bio comes back to the profile tab" do
    patch profile_settings_path, params: { user: { tagline: "Making a thing." } }

    assert_redirected_to settings_path(tab: "profile")
    assert_equal "Making a thing.", @user.reload.tagline
  end

  test "the card colour is picked from the palette and shows on the profile" do
    patch profile_settings_path, params: { user: { card_color: "grape" } }
    assert_equal "grape", @user.reload.card_color

    patch profile_settings_path, params: { user: { card_color: "hotpink" } }
    assert_equal "grape", @user.reload.card_color

    get profile_path(@user.username)
    assert_select "aside.profile-card.profile-card--grape"

    get settings_path(tab: "profile")
    assert_select ".card-swatch input[type=radio][value=grape][checked]"
    assert_select ".card-swatch input[type=radio]", count: User::CARD_COLORS.size
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/profile_card_grape.html"), response.body)
  end

  test "a profile frame can be worn only once it's unlocked" do
    get settings_path(tab: "profile")
    assert_select ".frame-swatch--locked input[value=brass][disabled]"

    patch profile_settings_path, params: { user: { profile_frame: "brass" } }
    assert_nil @user.reload.profile_frame

    @user.unlocks.create!(kind: :profile_frame, key: "brass")
    patch profile_settings_path, params: { user: { profile_frame: "brass" } }
    assert_equal "brass", @user.reload.profile_frame

    patch profile_settings_path, params: { user: { profile_frame: "halo" } }
    assert_equal "brass", @user.reload.profile_frame

    get profile_path(@user.username)
    assert_select ".profile-card__frame--brass .profile-card__portrait"

    get settings_path(tab: "profile")
    assert_select ".frame-swatch input[value=brass][checked]"
    assert_select ".frame-swatch--locked input[value=brass]", count: 0
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/profile_frame_settings.html"), response.body)

    patch profile_settings_path, params: { user: { profile_frame: "" } }
    assert_nil @user.reload.profile_frame

    get inventory_path
    assert_select "#inventory-panel-cosmetics", text: /Brass Ring/
  end

  test "signed out, the settings page is unreachable" do
    delete sign_out_path

    get profile_settings_path

    assert_redirected_to root_path
  end
end
