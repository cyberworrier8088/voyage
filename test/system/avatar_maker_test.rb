# frozen_string_literal: true

require "application_system_test_case"

class AvatarMakerTest < ApplicationSystemTestCase
  test "a member builds an avatar from the profile page and it becomes their portrait" do
    user = create_user(username: "tilde", avatar_url: "https://avatars.slack-edge.com/old.png")
    sign_in_as(user)

    visit profile_path("tilde")
    click_link "Edit"
    assert_current_path settings_path(tab: "profile"), wait: 10
    find(".avatar-edit__button").click
    assert_selector "#avatar-dialog[open]"

    click_button "Eyes"
    choose "Left eye 11", allow_label_click: true
    click_button "Same on both sides"
    set_colour("face", hue: 4, saturation: 24, lightness: 12)
    click_button "Mouth"
    choose "Mouth 7", allow_label_click: true
    assert_equal "fff500", find("#avatar-face_color", visible: :all).value
    click_button "Neckwear"
    check "Neckwear 5", allow_label_click: true
    assert_includes find(".avatar-maker__preview .avatar-maker__layer[data-layer='neckwear'][data-item='5'][data-group='neckwear_shade']", visible: :all)[:style], "/neckwear/5"
    click_button "Headwear"
    check "Headwear 2", allow_label_click: true
    assert_includes find(".avatar-maker__preview .avatar-maker__layer[data-layer='headwear'][data-item='2']:not(.avatar-maker__layer--fixed)", visible: :all)[:style], "/headwear/2"
    assert_includes find(".avatar-maker__preview .avatar-maker__layer--fixed[data-layer='headwear'][data-item='2']")[:style], "/headwear_fixed/2"
    assert_no_field "Flip to the other side"
    check "Headwear 14", allow_label_click: true
    check "Flip to the other side"
    assert_selector ".avatar-maker__part--flipped[data-layer='headwear']", visible: :all
    screenshot("avatar-maker-headwear-flipped")
    uncheck "Flip to the other side"
    uncheck "Headwear 14", allow_label_click: true
    check "Headwear 6", allow_label_click: true
    assert find(".avatar-maker__preview .avatar-maker__layer--fixed[data-layer='headwear'][data-item='6']", visible: :all)[:hidden]
    assert_no_field "Flip to the other side"
    screenshot("avatar-maker-headwear")
    click_button "Hands"
    assert find("#avatar-left_hand-3", visible: :all).disabled?
    screenshot("avatar-maker-hands")
    within("#avatar-panel-hands") { first("button", text: "Raise it").click }
    choose "Left hand 3", allow_label_click: true
    assert find("#avatar-right_hand-3", visible: :all).disabled?
    click_button "Arms"
    assert find("#avatar-left_arm-4", visible: :all).checked?
    choose "Left arm 2", allow_label_click: true
    set_colour("arms", hue: 0, saturation: 24, lightness: 12)
    set_colour("arms_ink", hue: 17, saturation: 24, lightness: 12)
    click_button "Body"
    assert_no_selector "#avatar-panel-body .avatar-maker__option"
    set_colour("body", hue: 8, saturation: 12, lightness: 12)

    eye = find(".avatar-maker__preview .avatar-maker__layer--tone[data-avatar-target=layer][data-layer='left_eye']", visible: :all)
    assert_includes eye[:style], "/left_eye/11"
    assert_includes eye[:style], "rgb(255, 245, 0)"
    assert_includes find(".avatar-maker__preview .avatar-maker__layer[data-avatar-target=layer][data-layer='base']", visible: :all)[:style], "rgb(74, 191, 64)"
    assert_includes find(".avatar-maker__preview .avatar-maker__layer--tone[data-avatar-target=layer][data-layer='left_arm']", visible: :all)[:style], "rgb(255, 0, 0)"
    assert_includes find(".avatar-maker__preview .avatar-maker__layer[data-avatar-target=layer][data-layer='left_arm'][data-group='arms_ink']", visible: :all)[:style], "rgb(20, 0, 255)"
    assert_includes find(".avatar-maker__preview .avatar-maker__layer[data-avatar-target=layer][data-layer='neckwear'][data-item='5'][data-group='neckwear_shade']", visible: :all)[:style], "rgb(127, 45, 53)"
    assert find(".avatar-maker__preview .avatar-maker__layer--tone[data-avatar-target=layer][data-layer='left_hand']", visible: :all)[:hidden]
    assert find("#avatar-left_hand-none", visible: :all).checked?
    assert find("#avatar-right_eye-11", visible: :all).checked?
    screenshot("avatar-maker")

    page.driver.browser.manage.window.resize_to(375, 900)
    screenshot("avatar-maker-phone")
    page.driver.browser.manage.window.resize_to(2000, 800)
    click_button "Background"
    set_colour("backdrop_color", hue: 14, saturation: 14, lightness: 19)
    assert_includes find(".avatar-maker__preview")[:style], "rgb(171, 211, 233)"
    screenshot("avatar-maker-wide")
    page.driver.browser.manage.window.resize_to(1400, 720)
    click_button "Eyes"
    screenshot("avatar-maker-short")
    page.driver.browser.manage.window.resize_to(1400, 1100)

    within(".avatar-edit") { click_button "Save" }
    assert_selector ".toast", text: "Avatar saved.", wait: 10
    assert_current_path settings_path(tab: "profile")
    assert_includes find(".avatar-edit__preview .avatar-maker__layer--tone[data-avatar-target=layer][data-layer='left_eye']", visible: :all)[:style],
                    "/left_eye/11"
    screenshot("avatar-maker-settings")
    visit profile_path("tilde")

    user.reload
    assert user.custom_avatar?
    assert_equal({ "left_eye" => "11", "right_eye" => "11", "mouth" => "7", "neckwear" => [ "5" ], "left_hand" => "none",
                   "body_color" => "4abf40", "arms_color" => "ff0000", "face_color" => "fff500", "arms_ink" => "1400ff" },
                 user.avatar_parts.slice("left_eye", "right_eye", "mouth", "neckwear", "left_hand", "body_color",
                                         "arms_color", "face_color", "arms_ink"))
    assert user.avatar.attached?
    assert_equal "image/png", user.avatar.content_type
    assert_includes find(".profile-card__portrait")[:src], "/rails/active_storage"
    screenshot("avatar-maker-profile")

    visit settings_path(tab: "profile")
    find(".avatar-edit__button").click
    assert find("#avatar-left_eye-11", visible: :all).checked?
    assert find("#avatar-left_hand-none", visible: :all).checked?

    8.times do
      click_button "Shuffle"
      assert_selector ".avatar-maker__parts input[type=radio]:checked", count: Avatar::CHOSEN.size - Avatar::MULTI.size, visible: :all
      colour = ->(key) { find("#avatar-#{key}", visible: :all).value }
      assert_includes Avatar::PALETTE.keys, colour.("body_color")
      assert_includes Avatar::PALETTE.keys, colour.("arms_color")
      assert_not_equal colour.("body_color"), colour.("background_color")
      assert_not_equal colour.("arms_color"), colour.("arms_ink")
      Avatar::HAND_OF.each do |arm, hand|
        raised = find("input[name='avatar[#{arm}]']:checked", visible: :all).value == Avatar::RAISED_ARM
        chosen = find("input[name='avatar[#{hand}]']:checked", visible: :all).value
        assert raised || chosen == Avatar::NONE, "#{hand} #{chosen} chosen without the raised #{arm}"
      end
    end
  end

  private

  def set_colour(key, hue:, saturation:, lightness:)
    within(".avatar-maker__picker") do
      slider = ".avatar-maker__color[data-group='#{key}']"
      find("#{slider} input[data-channel=hue]").set(hue)
      find("#{slider} input[data-channel=saturation]").set(saturation)
      find("#{slider} input[data-channel=lightness]").set(lightness)
    end
  end
end
