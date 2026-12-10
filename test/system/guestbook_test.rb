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

  test "a visitor can't unlock the guestbook, and a hovered sticker's tip sits above its neighbours" do
    GuestbookSticker.create!(user: @page, placer: create_user(username: "sly"), kind: "avatar", x: 0.7, y: 0.22, rotation: 0)
    sign_in_as(@visitor)
    visit profile_path("bramric")

    assert_no_selector "#guestbook .guestbook__lock"
    find("#guestbook .guestbook__sticker", match: :first).hover
    tip = find("#guestbook .guestbook__tip", visible: :visible)
    on_top = page.evaluate_script(<<~JS, tip.native)
      ((tip) => {
        tip.style.pointerEvents = "auto"
        const box = tip.getBoundingClientRect()
        return [ [box.left + 4, box.top + 4], [box.right - 4, box.bottom - 4] ]
          .every(([x, y]) => document.elementFromPoint(x, y)?.closest(".guestbook__tip") === tip)
      })(arguments[0])
    JS
    assert on_top, "the sticker tip is covered"
    screenshot "guestbook-tip"

    find("#guestbook .guestbook__tray-sticker[data-kind=cassette]").hover
    sleep 0.3
    screenshot "guestbook-tray-peel"

    find("#guestbook .guestbook__tray-sticker[data-kind=cassette]").double_click
    assert_selector "#guestbook .guestbook__tray-sticker.is-used[data-kind=cassette]"
    sleep 0.5
    assert_selector "#guestbook .guestbook__sticker", count: 3
    assert_equal 1, @page.guestbook_stickers.where(placer: @visitor, kind: "cassette").count
  end

  test "the owner unlocks the guestbook to move or remove stickers others placed" do
    sign_in_as(@page)
    visit profile_path("bramric")
    sticker = @page.guestbook_stickers.sole

    assert_selector "#guestbook.is-locked"
    assert_selector "#guestbook .guestbook__tray", visible: :visible
    placed = find("#guestbook .guestbook__sticker")
    drag(from: placed, to: find("#guestbook .guestbook__page"), at: [ 0.3, 0.6 ])
    sleep 0.5
    assert_in_delta 0.7, sticker.reload.x.to_f, 0.001
    placed.hover
    assert_no_selector "#guestbook .guestbook__remove", visible: :visible
    screenshot "guestbook-owner-locked"

    find("#guestbook .guestbook__lock").click
    assert_selector "#guestbook .guestbook__lock[aria-pressed=true]"
    drag(from: placed, to: find("#guestbook .guestbook__page"), at: [ 0.3, 0.6 ])
    eventually { (sticker.reload.x.to_f - 0.3).abs < 0.03 }
    assert_in_delta 0.3, sticker.x.to_f, 0.03
    placed.hover
    screenshot "guestbook-owner-unlocked"
    dismiss_confirm { find("#guestbook .guestbook__remove").click }
    assert_selector "#guestbook .guestbook__sticker"
    assert GuestbookSticker.exists?(sticker.id)
    accept_confirm("Remove this sticker?") { find("#guestbook .guestbook__remove").click }
    assert_no_selector "#guestbook .guestbook__sticker"
    assert_selector "#guestbook:not(.is-locked) .guestbook__lock[aria-pressed=true]"
    screenshot "guestbook-owner-removed"
  end

  test "a full activity list scrolls instead of shrinking the guestbook, and the tray stays inside it" do
    5.times do |i|
      other = create_user(username: "longusernamefortest#{i}")
      ProfileComment.create!(user: other, author: @page, body: "Good work.")
    end
    Stickers.special_keys.each { |key| @visitor.sticker_grants.find_or_create_by!(key: key) }
    sign_in_as(@visitor)
    page.current_window.resize_to(1400, 800)
    visit profile_path("bramric")

    assert_selector "[data-testid=profile-activity] .activity-list > li", count: 5
    guestbook = find("#guestbook").native
    assert_operator guestbook.size.height, :>=, 320
    edge = guestbook.location.x + guestbook.size.width
    all("#guestbook .guestbook__tray-sticker", visible: :all).each do |sticker|
      assert_operator sticker.native.location.x + sticker.native.size.width, :<=, edge
    end
    screenshot "guestbook-full-activity"
  ensure
    page.current_window.resize_to(1400, 1100)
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
