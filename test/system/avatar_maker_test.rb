# frozen_string_literal: true

require "application_system_test_case"

class AvatarMakerTest < ApplicationSystemTestCase
  test "a member builds an avatar from the profile page and it becomes their portrait" do
    user = create_user(username: "tilde", avatar_url: "https://avatars.slack-edge.com/old.png")
    sign_in_as(user)

    visit profile_path("tilde")
    click_link "Edit"
    assert_current_path settings_path(tab: "profile"), wait: 10
    assert_no_selector ".avatar-edit__button"
    screenshot("avatar-maker-settings-card")
    page.driver.browser.manage.window.resize_to(375, 900)
    assert_selector ".avatar-edit__button"
    page.driver.browser.manage.window.resize_to(1400, 1100)
    within(".profile-card") { click_button "Edit avatar" }
    assert_selector "#avatar-dialog[open]"

    click_button "Eyes"
    choose "Left eye 11", allow_label_click: true
    click_button "Same on both sides"
    set_colour("face", hue: 4)
    click_button "Mouth"
    choose "Mouth 7", allow_label_click: true
    assert_equal "d9d226", find("#avatar-face_color", visible: :all).value
    click_button "Neckwear"
    check "Necktie", allow_label_click: true
    assert_includes find(".avatar-maker__preview .avatar-maker__layer[data-layer='neckwear'][data-item='5'][data-group='neckwear_shade']", visible: :all)[:style], "/neckwear/5"
    click_button "Headwear"
    check "Beanie", allow_label_click: true
    assert_includes find(".avatar-maker__preview .avatar-maker__layer[data-layer='headwear'][data-item='2']:not(.avatar-maker__layer--fixed)", visible: :all)[:style], "/headwear/2"
    assert_includes find(".avatar-maker__preview .avatar-maker__layer--fixed[data-layer='headwear'][data-item='2']")[:style], "/headwear_fixed/2"
    assert_no_field "Flip to the other side"
    check "Headset", allow_label_click: true
    check "Flip to the other side"
    assert_selector ".avatar-maker__part--flipped[data-layer='headwear']", visible: :all
    screenshot("avatar-maker-headwear-flipped")
    uncheck "Flip to the other side"
    uncheck "Headset", allow_label_click: true
    check "Round glasses", allow_label_click: true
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
    set_colour("arms", hue: 0)
    set_colour("arms_ink", hue: 17)
    click_button "Body"
    assert_no_selector "#avatar-panel-body .avatar-maker__option"
    set_colour("body", hue: 8)

    eye = find(".avatar-maker__preview .avatar-maker__layer--tone[data-avatar-target=layer][data-layer='left_eye']", visible: :all)
    assert_includes eye[:style], "/left_eye/11"
    assert_includes eye[:style], "rgb(217, 210, 38)"
    assert_includes find(".avatar-maker__preview .avatar-maker__layer[data-avatar-target=layer][data-layer='base']", visible: :all)[:style], "rgb(53, 217, 38)"
    assert_includes find(".avatar-maker__preview .avatar-maker__layer--tone[data-avatar-target=layer][data-layer='left_arm']", visible: :all)[:style], "rgb(217, 38, 38)"
    assert_includes find(".avatar-maker__preview .avatar-maker__layer[data-avatar-target=layer][data-layer='left_arm'][data-group='arms_ink']", visible: :all)[:style], "rgb(53, 38, 217)"
    assert_includes find(".avatar-maker__preview .avatar-maker__layer[data-avatar-target=layer][data-layer='neckwear'][data-item='5'][data-group='neckwear_shade']", visible: :all)[:style], "rgb(127, 45, 53)"
    assert find(".avatar-maker__preview .avatar-maker__layer--tone[data-avatar-target=layer][data-layer='left_hand']", visible: :all)[:hidden]
    assert find("#avatar-left_hand-none", visible: :all).checked?
    assert find("#avatar-right_eye-11", visible: :all).checked?
    screenshot("avatar-maker")

    page.driver.browser.manage.window.resize_to(375, 900)
    screenshot("avatar-maker-phone")
    page.driver.browser.manage.window.resize_to(2000, 800)
    click_button "Background"
    set_colour("backdrop_color", hue: 14)
    assert_includes find(".avatar-maker__preview")[:style], "rgb(38, 152, 217)"
    set_colour("backdrop_color", saturation: 0)
    assert_includes find(".avatar-maker__preview")[:style], "rgb(96, 136, 159)"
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
                   "body_color" => "35d926", "arms_color" => "d92626", "face_color" => "d9d226", "arms_ink" => "3526d9",
                   "backdrop_color" => "60889f" },
                 user.avatar_parts.slice("left_eye", "right_eye", "mouth", "neckwear", "left_hand", "body_color",
                                         "arms_color", "face_color", "arms_ink", "backdrop_color"))
    assert user.avatar.attached?
    assert_equal "image/png", user.avatar.content_type
    assert_includes find(".profile-card__portrait")[:src], "/rails/active_storage"
    screenshot("avatar-maker-profile")

    visit settings_path(tab: "profile")
    within(".profile-card") { click_button "Edit avatar" }
    assert find("#avatar-left_eye-11", visible: :all).checked?
    assert find("#avatar-left_hand-none", visible: :all).checked?
    click_button "Background"
    within(".avatar-maker__picker .avatar-maker__color[data-group='backdrop_color']") do
      assert_selector "input[data-channel=hue]" do |slider|
        slider.value == "14"
      end
      assert_selector "input[data-channel=saturation]" do |slider|
        slider.value == "0"
      end
    end
    assert_equal "2", find(".avatar-maker__picker .avatar-maker__color[data-group='body'] input[data-channel=saturation]", visible: :all).value
    screenshot("avatar-maker-saturation")
    execute_script("document.cookie = 'theme=dark; path=/'")
    visit settings_path(tab: "profile")
    within(".profile-card") { click_button "Edit avatar" }
    click_button "Background"
    assert_selector "html[data-theme=dark]"
    screenshot("avatar-maker-saturation-dark")

    8.times do
      click_button "Shuffle"
      assert_selector ".avatar-maker__parts input[type=radio]:checked", count: Avatar::CHOSEN.size - Avatar::MULTI.size, visible: :all
      colour = ->(key) { find("#avatar-#{key}", visible: :all).value }
      assert_includes Avatar::PALETTE.keys, colour.("body_color")
      assert_includes Avatar::PALETTE.keys, colour.("arms_color")
      Avatar::OFF_BODY.each do |group|
        assert_not Avatar.similar?(colour.("body_color"), colour.("#{group}_color")), "#{group} matches the body"
      end
      Avatar::INK_KEYS.each do |group, ink|
        [ "#{group}_color", "body_color" ].each do |key|
          assert_not Avatar.similar?(colour.(key), colour.(ink)), "#{ink} matches #{key}"
        end
      end
      Avatar::HAND_OF.each do |arm, hand|
        raised = find("input[name='avatar[#{arm}]']:checked", visible: :all).value == Avatar::RAISED_ARM
        chosen = find("input[name='avatar[#{hand}]']:checked", visible: :all).value
        assert raised || chosen == Avatar::NONE, "#{hand} #{chosen} chosen without the raised #{arm}"
      end
    end
  end

  private

  def set_colour(key, hue: nil, saturation: nil)
    within(".avatar-maker__picker .avatar-maker__color[data-group='#{key}']") do
      find("input[data-channel=hue]").set(hue) if hue
      find("input[data-channel=saturation]").set(saturation) if saturation
    end
  end
end
