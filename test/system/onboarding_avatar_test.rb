# frozen_string_literal: true

require "application_system_test_case"

class OnboardingAvatarTest < ApplicationSystemTestCase
  test "a stranger edits the avatar shown at the username step without leaving the scene" do
    visit root_path
    within(first(".landing-ticket")) do
      fill_in "Your email", with: "stranger@example.com"
      click_button "Start your voyage"
    end
    assert_current_path onboarding_path(step: "character")

    assert_selector ".avatar-edit__button", visible: :all, wait: 10
    play_until_ask
    screenshot("onboarding-avatar-claim")

    find(".avatar-edit__button").click
    assert_selector "#avatar-dialog[open]"
    panel_height = "document.querySelector('#avatar-dialog .gate__panel').getBoundingClientRect().height"
    settle_the_screen
    short = evaluate_script(panel_height)
    click_button "Headwear"
    screenshot("onboarding-avatar-dialog")
    assert_equal short, evaluate_script(panel_height), "the modal resized for the longest tab instead of scrolling"
    assert evaluate_script("document.querySelector('#avatar-dialog .gate__panel').getBoundingClientRect().bottom <= window.innerHeight"),
           "the dialog panel runs past the bottom of the viewport"
    click_button "Eyes"
    choose "Left eye 3", allow_label_click: true
    click_button "Done"
    assert_no_selector "#avatar-dialog[open]"
    eye = find(".avatar-edit__preview .avatar-maker__layer--tone[data-avatar-target=layer][data-layer='left_eye']", visible: :all)
    assert_includes eye[:style], "/left_eye/3"
    screenshot("onboarding-avatar-claim-edited")

    fill_in "user[username]", with: "bramwyn"
    click_button "Continue"

    # The dialogue drives the forms; submitting them directly skips the scripted lines.
    assert_selector "#character", visible: :all, wait: 10
    execute_script(<<~JS)
      document.querySelector("#user_experience_level_experienced").checked = true
      document.getElementById("character").requestSubmit()
    JS
    assert_selector "#accept-quest", visible: :all, wait: 10
    execute_script('document.getElementById("accept-quest").requestSubmit()')
    assert_text "Hack Club Auth", wait: 10

    # The request phase is POST-only, so the callback is visited directly as sign_in_as does.
    OmniAuth.config.mock_auth[:hack_club] = OmniAuth::AuthHash.new(
      provider: "hack_club", uid: "ident!stranger",
      info: { email: "stranger@example.com", name: "A Stranger" },
      extra: { raw_info: { "email" => "stranger@example.com", "name" => "A Stranger" } }
    )
    visit "/auth/hack_club/callback"
    assert_text "nice to meet you", wait: 10

    user = User.find_by!(hca_id: "ident!stranger")
    assert_equal "bramwyn", user.username
    assert_equal "3", user.avatar_parts["left_eye"]
    assert_predicate user.avatar, :attached?
  end

  private

  def play_until_ask
    # A fade-in scene waits for its video and a fixed delay before showing the dialogue.
    assert_selector ".scene--js:not(.scene--waiting) .scene__lines", wait: 15
    20.times do
      break if has_selector?(".scene__ask:not([hidden])", wait: 1)

      find(".scene__lines").click
    end
    assert_selector ".scene__ask:not([hidden])"
  end
end
