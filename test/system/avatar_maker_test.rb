# frozen_string_literal: true

require "application_system_test_case"

class AvatarMakerTest < ApplicationSystemTestCase
  test "a member builds an avatar from the profile page and it becomes their portrait" do
    user = create_user(username: "tilde", avatar_url: "https://avatars.slack-edge.com/old.png")
    sign_in_as(user)

    visit profile_path("tilde")
    click_link "Edit profile"
    assert_current_path settings_path(tab: "profile")
    find(".avatar-edit__button").click
    assert_selector "#avatar-dialog[open]"

    click_button "Eyes"
    choose "Left eye 11", allow_label_click: true
    click_button "Same on both sides"
    find("#avatar-panel-eyes label[title='Light Gold']").click
    click_button "Mouth"
    choose "Mouth 7", allow_label_click: true
    assert find("#avatar-face_color-f6e67e-mouth", visible: :all).checked?
    click_button "Neckwear"
    choose "Neckwear 5", allow_label_click: true
    click_button "Headwear"
    choose "Headwear 2", allow_label_click: true
    assert_includes find(".avatar-maker__preview .avatar-maker__layer--fixed[data-layer='headwear']")[:style], "/headwear_fixed/2"
    assert_no_field "Flip to the other side"
    choose "Headwear 14", allow_label_click: true
    check "Flip to the other side"
    assert_selector ".avatar-maker__part--flipped[data-layer='headwear']", visible: :all
    screenshot("avatar-maker-headwear-flipped")
    uncheck "Flip to the other side"
    choose "Headwear 6", allow_label_click: true
    assert find(".avatar-maker__preview .avatar-maker__layer--fixed[data-layer='headwear']", visible: :all)[:hidden]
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
    find("#avatar-panel-arms label[title='Raspberry Plum']").click
    click_button "Body"
    assert_no_selector "#avatar-panel-body .avatar-maker__option"
    find("#avatar-panel-body label[title='Moss Green']").click

    eye = find(".avatar-maker__preview .avatar-maker__layer[data-avatar-target=layer][data-layer='left_eye']", visible: :all)
    assert_includes eye[:style], "/left_eye/11"
    assert_includes eye[:style], "rgb(246, 230, 126)"
    assert_includes find(".avatar-maker__preview .avatar-maker__layer[data-avatar-target=layer][data-layer='base']", visible: :all)[:style], "rgb(111, 190, 85)"
    assert_includes find(".avatar-maker__preview .avatar-maker__layer[data-avatar-target=layer][data-layer='left_arm']", visible: :all)[:style], "rgb(159, 56, 128)"
    assert find(".avatar-maker__preview .avatar-maker__layer[data-avatar-target=layer][data-layer='left_hand']", visible: :all)[:hidden]
    assert find("#avatar-left_hand-none", visible: :all).checked?
    assert find("#avatar-right_eye-11", visible: :all).checked?
    screenshot("avatar-maker")

    page.driver.browser.manage.window.resize_to(375, 900)
    screenshot("avatar-maker-phone")
    page.driver.browser.manage.window.resize_to(2000, 800)
    click_button "Background"
    screenshot("avatar-maker-wide")
    page.driver.browser.manage.window.resize_to(1400, 720)
    click_button "Eyes"
    screenshot("avatar-maker-short")
    page.driver.browser.manage.window.resize_to(1400, 1100)

    click_button "Save avatar"
    assert_current_path settings_path(tab: "profile")
    assert_text "Avatar saved."
    assert_includes find(".avatar-edit__preview .avatar-maker__layer[data-avatar-target=layer][data-layer='left_eye']", visible: :all)[:style],
                    "/left_eye/11"
    screenshot("avatar-maker-settings")
    visit profile_path("tilde")

    user.reload
    assert user.custom_avatar?
    assert_equal({ "left_eye" => "11", "right_eye" => "11", "mouth" => "7", "neckwear" => "5", "left_hand" => "none",
                   "body_color" => "6fbe55", "arms_color" => "9f3880", "face_color" => "f6e67e" },
                 user.avatar_parts.slice("left_eye", "right_eye", "mouth", "neckwear", "left_hand", "body_color",
                                         "arms_color", "face_color"))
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
      assert_selector ".avatar-maker__parts input[type=radio]:checked", count: Avatar::CHOSEN.size + Avatar::TABS.size, visible: :all
      Avatar::HAND_OF.each do |arm, hand|
        raised = find("input[name='avatar[#{arm}]']:checked", visible: :all).value == Avatar::RAISED_ARM
        chosen = find("input[name='avatar[#{hand}]']:checked", visible: :all).value
        assert raised || chosen == Avatar::NONE, "#{hand} #{chosen} chosen without the raised #{arm}"
      end
    end
  end

  test "the Slack push is only offered once Slack is connected" do
    user = create_user(username: "tilde")
    sign_in_as(user)

    visit settings_path(tab: "profile")
    find(".avatar-edit__button").click
    assert_button "Use as Slack photo"
    assert_no_field "slack_photo"

    user.update!(slack_user_token: "xoxp-test")
    visit settings_path(tab: "profile")
    find(".avatar-edit__button").click
    assert_checked_field "Also set it as my Slack photo"
    assert_no_button "Use as Slack photo"
    assert_button "Disconnect Slack"
  end
end
