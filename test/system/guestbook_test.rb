# frozen_string_literal: true

require "application_system_test_case"

class GuestbookStickersTest < ApplicationSystemTestCase
  setup do
    @page = create_user(username: "bramric", name: "Bram")
    @visitor = create_user(username: "cornifer", name: "Cornifer")
    @visitor.sticker_grants.create!(key: "cassette")
    GuestbookSticker.create!(user: @page, placer: create_user(username: "iselda"), kind: "avatar", x: 0.7, y: 0.3, rotation: 8,
                             created_at: Time.zone.local(2026, 9, 14, 15, 2))
  end

  test "a sticker is peeled from the tray onto the page, then slid and turned" do
    sign_in_as(@visitor)
    visit profile_path("bramric")

    assert_selector "#guestbook .guestbook__sticker", count: 1
    assert_selector "#guestbook .guestbook__tray-sticker", count: 4
    find("#guestbook .guestbook__sticker").hover
    assert_selector "#guestbook .guestbook__tip", text: "@iselda · 14 Sep 2026, 15:02", visible: :visible
    screenshot "guestbook-hover"

    page_box = find("#guestbook .guestbook__page")
    tray_sticker = find("#guestbook .guestbook__tray-sticker[data-kind=cassette]")
    drag(from: tray_sticker, to: page_box, at: [ 0.25, 0.7 ])

    assert_selector "#guestbook .guestbook__sticker", count: 2
    sticker = @page.guestbook_stickers.find_by!(placer: @visitor, kind: "cassette")
    assert_in_delta 0.25, sticker.x.to_f, 0.03
    assert_in_delta 0.7, sticker.y.to_f, 0.03
    assert_selector "#guestbook .guestbook__tray-sticker.is-used[data-kind=cassette]"
    assert_selector "#guestbook .guestbook__sticker.is-mine .guestbook__rotate"

    mine = find("#guestbook .guestbook__sticker.is-mine")
    drag(from: mine, to: find("#guestbook .guestbook__page"), at: [ 0.5, 0.4 ])
    eventually { (sticker.reload.x.to_f - 0.5).abs < 0.03 }
    assert_in_delta 0.5, sticker.reload.x.to_f, 0.03
    assert_in_delta 0.4, sticker.y.to_f, 0.03

    mine.hover
    handle = find("#guestbook .guestbook__sticker.is-mine .guestbook__rotate")
    before = sticker.reload.rotation
    page.driver.browser.action.click_and_hold(handle.native).move_by(0, 60).release.perform
    eventually { sticker.reload.rotation != before }
    assert (sticker.rotation - before).abs > 20, "rotation went from #{before} to #{sticker.rotation}"
    screenshot "guestbook-stickers"

    x_before, tilt_before = sticker.reload.then { [ it.x.to_f, it.rotation ] }
    page.execute_script("arguments[0].focus()", handle)
    assert_selector "#guestbook .guestbook__rotate:focus", visible: :visible
    page.driver.browser.action.send_keys(:right, :right).key_down(:shift).send_keys(:down).key_up(:shift).perform
    eventually { sticker.reload.x.to_f != x_before }
    assert_in_delta x_before + 0.04, sticker.x.to_f, 0.001
    assert_equal tilt_before + 15, sticker.rotation

    other = find("#guestbook .guestbook__sticker:not(.is-mine)")
    assert_no_selector "#guestbook .guestbook__sticker:not(.is-mine) .guestbook__rotate", visible: :all
    assert_equal "/u/iselda", other.find("a")[:href].then { URI(it).path }
  end

  test "the owner gets a tray too and sticks in their own guestbook" do
    sign_in_as(@page)
    visit profile_path("bramric")

    assert_selector "#guestbook .guestbook__tray-sticker", count: 3
    drag(from: find("#guestbook .guestbook__tray-sticker[data-kind=heart]"), to: find("#guestbook .guestbook__page"), at: [ 0.3, 0.3 ])

    assert_selector "#guestbook .guestbook__sticker.is-mine", count: 1
    assert_equal "heart", @page.guestbook_stickers.find_by!(placer: @page).kind
    screenshot "guestbook-owner"
  end

  private

  # Pointer-event drags: Selenium's drag_and_drop uses the HTML5 drag API, which the page doesn't listen to.
  def drag(from:, to:, at:)
    width, height = to.native.size.width, to.native.size.height
    target_x = (at[0] - 0.5) * width
    target_y = (at[1] - 0.5) * height
    page.driver.browser.action
        .move_to(from.native).click_and_hold
        .move_by(5, 5)
        .move_to(to.native, target_x.round, target_y.round)
        .release.perform
  end
end
