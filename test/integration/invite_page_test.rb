# frozen_string_literal: true

require "test_helper"

class InvitePageTest < ActionDispatch::IntegrationTest
  setup do
    @inviter = create_user(username: "bramric")
    @prize = ShopItem.create!(name: "Pocket Lantern", tier: :micro, kind: :fun)
    @prize.shop_item_regions.create!(region: :usa, hours: 4)
    @prize.image.attach(screenshot_upload)
    create_tutorial_reward
  end

  test "a visitor sees who invited them, the prizes, and a way to sign in" do
    get invite_path("bramric")

    assert_response :success
    assert_select "h1", text: "@bramric invited you to join #{Keep::NAME}"
    assert_select ".landing-reel__card", text: /Pocket Lantern/
    assert_select ".landing-reel__card", text: /sticker/i, count: 0
    assert_select "form[action=?]", start_onboarding_path
    assert_select "form[action=?]", auth_request_path(provider: "hack_club")
    FileUtils.mkdir_p(Rails.root.join("tmp/screenshots"))
    File.write(Rails.root.join("tmp/screenshots/invite_page.html"), response.body)
  end

  test "a signed-in member is pointed home instead" do
    sign_in_as(create_user)

    get invite_path("bramric")

    assert_select "a[href=?]", overview_path, text: "Go in"
    assert_select "form[action=?]", start_onboarding_path, count: 0
  end

  test "an unknown name is not found" do
    get invite_path("nobody")

    assert_response :not_found
  end

  test "the circuit page offers the invite link" do
    create_circuit(@inviter)
    sign_in_as(@inviter)
    get overview_path(book: "circuit")

    assert_select "[data-clipboard-target=source]", text: invite_url("bramric")
    assert_select "button", text: "Copy invite link"
  end
end
