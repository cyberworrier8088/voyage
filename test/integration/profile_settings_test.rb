# frozen_string_literal: true

require "test_helper"

class ProfileSettingsTest < ActionDispatch::IntegrationTest
  setup do
    @user = create_user(username: "bramric", character_name: "Bramric")
    sign_in_as(@user)
  end

  test "the corner pill is a link to your own page, and wears your name" do
    get overview_path

    assert_select ".account a[href=?]", profile_path("bramric") do
      assert_select ".account__name", text: "@bramric"
      assert_select "img.account__portrait"
    end
  end

  # The count is what the whole progression layer is denominated in, so it is
  # read off the ledger on every page rather than cached on the user.
  test "the corner pill carries the coin count" do
    LedgerEntry.grant!(user: @user, kind: :shipped)

    get overview_path

    assert_select ".account__coins", text: /#{@user.coins}/
    assert_select ".account__who[aria-label=?]", "Your page, @bramric."
  end

  # A number with no unit beside a name teaches nobody what it counts, and
  # neither tally has a page to click through to. Hover is not the only way to
  # read the sentence: a phone has no hover, and a phone is the first screen.
  test "each tally in the pill says what it is, on hover and on a tap" do
    get overview_path

    assert_select ".account__streak[title*=?]", "running"
    assert_select ".account__streak[title*=?]", "freeze"
    assert_select ".account__coins[title*=?]", "spend"
    assert_select ".account__streak a", count: 0
    assert_select ".account__coins a", count: 0

    assert_select ".account__streak[popovertarget=?]", "account-note-streak"
    assert_select "#account-note-streak[popover]", text: /running/
    assert_select ".account__coins[popovertarget=?]", "account-note-coins"
    assert_select "#account-note-coins[popover]", text: /spend/
  end

  # The gap between finishing onboarding and AssignUsernameJob landing a name.
  # A link to the map would have been a click that visibly does nothing.
  test "the corner pill is not a link while there is no name to link to" do
    unnamed = create_user(username: nil, character_name: "Cornifer")
    sign_in_as(unnamed)

    get overview_path

    assert_select ".account a", count: 0
    assert_select "span.account__who--waiting" do
      assert_select ".account__name", text: unnamed.display_name
      assert_select "img.account__portrait"
    end
  end

  test "the switch is on a page of its own, not on the profile" do
    get profile_settings_path

    assert_response :success
    assert_select "form[action=?] input[name=profile_public]", profile_settings_path

    get profile_path("bramric")

    assert_select "input[name=profile_public]", count: 0
  end

  # The address is handed out once. Editing it would break every link somebody
  # has already shared, so there is no field for it and the parameter is not
  # read: a hand-rolled request must not be able to do what the form cannot.
  test "the address is shown but cannot be edited" do
    get profile_settings_path

    assert_select "input[name=username]", count: 0
    assert_select "body", text: /#{Regexp.escape(profile_url("bramric"))}/
  end

  test "a username parameter is ignored, however it arrives" do
    patch profile_settings_path, params: { username: "corr", profile_public: "1" }

    assert_equal "bramric", @user.reload.username
    assert_empty @user.former_usernames
  end

  test "a username parameter cannot take a reserved name either" do
    patch profile_settings_path, params: { username: "admin", profile_public: "1" }

    assert_equal "bramric", @user.reload.username
  end

  # Otherwise switching it off leaves you on a 404 with no way back to the
  # switch. The panel on the page is a signpost to /profile, not the switch.
  test "your own page still renders once you have hidden it" do
    patch profile_settings_path, params: { profile_public: "0" }
    get profile_path("bramric")

    assert_response :success
    assert_select "a[href=?]", profile_settings_path
    # And the card panel is gone with it: that route is a 404 for a hidden
    # page, so the preview would be a broken image.
    assert_select "[data-controller=share]", count: 0
  end

  test "hiding it still hides it from everybody else" do
    patch profile_settings_path, params: { profile_public: "0" }
    delete sign_out_path

    get profile_path("bramric")

    assert_response :not_found
  end

  test "the switch goes both ways" do
    patch profile_settings_path, params: { profile_public: "0" }

    assert_not @user.reload.profile_public?

    patch profile_settings_path, params: { profile_public: "1" }

    assert_predicate @user.reload, :profile_public?
  end

  test "signed out, there is no switch to reach" do
    delete sign_out_path

    get profile_settings_path

    assert_redirected_to root_path

    patch profile_settings_path, params: { profile_public: "0" }

    assert_redirected_to root_path
    assert_predicate @user.reload, :profile_public?
  end
end
