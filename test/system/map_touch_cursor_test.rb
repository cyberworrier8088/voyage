require "application_system_test_case"

class MapTouchCursorTest < ApplicationSystemTestCase
  driven_by :selenium, using: :headless_chrome, options: { name: :map_touch_chrome }

  setup do
    browser = page.driver.browser
    browser.execute_cdp("Emulation.setDeviceMetricsOverride", width: 390, height: 844,
                                                              deviceScaleFactor: 1, mobile: true)
    browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: true)
  end

  teardown do
    page.driver.browser.execute_cdp("Emulation.setTouchEmulationEnabled", enabled: false)
    page.driver.browser.execute_cdp("Emulation.clearDeviceMetricsOverride")
  end

  SEND_TOUCH = <<~JS
    const map = document.querySelector(".overview__stage-svg")
    const box = map.getBoundingClientRect()
    window.touchPoint = { x: box.left + box.width / 2, y: box.top + box.height / 2 }
    window.sendTouch = (type, x, y) => map.dispatchEvent(new PointerEvent(type, {
      bubbles: true, pointerType: "touch", pointerId: 7, isPrimary: true, clientX: x, clientY: y
    }))
    window.touchMoveBlocked = () => {
      const touch = new Touch({ identifier: 7, target: map, clientX: touchPoint.x, clientY: touchPoint.y })
      const event = new TouchEvent("touchmove", { bubbles: true, cancelable: true, touches: [ touch ] })
      map.dispatchEvent(event)
      return event.defaultPrevented
    }
  JS

  test "the map still scrolls and zooms on a phone" do
    sign_in_as create_veteran
    visit overview_path

    assert_no_selector "button[aria-label='Touch cursor']"
    assert_equal "pan-y pinch-zoom",
                 evaluate_script("getComputedStyle(document.querySelector('.overview__stage-svg')).touchAction")
    screenshot "map-touch-mode"
  end

  test "the reaction bar hides while the chat dock is open on a phone" do
    sign_in_as create_veteran
    visit overview_path
    find(".emote-bar__key--chat").click
    assert_selector ".map-chat-dock", visible: :visible
    assert_no_selector ".emote-bar", visible: :visible
    screenshot "map-touch-chat"

    find(".map-chat-dock__input").send_keys(:escape)
    assert_selector ".emote-bar", visible: :visible
  end

  test "a quick swipe on the map scrolls instead of moving the cursor" do
    sign_in_as create_veteran
    visit overview_path
    assert_selector ".map-cursor--self", visible: :all

    page.execute_script(SEND_TOUCH)
    page.execute_script(<<~JS)
      sendTouch("pointerdown", touchPoint.x, touchPoint.y)
      sendTouch("pointermove", touchPoint.x, touchPoint.y - 40)
    JS
    sleep 0.5
    assert_equal false, evaluate_script("touchMoveBlocked()")
    assert_no_selector ".map-cursor--self.map-cursor--touch", visible: :visible
  end

  test "holding then dragging on the map moves the touch cursor without opening a region" do
    sign_in_as create_veteran
    visit overview_path
    assert_selector ".map-cursor--self", visible: :all

    page.execute_script(SEND_TOUCH)
    page.execute_script("sendTouch('pointerdown', touchPoint.x, touchPoint.y)")
    assert_selector ".map-cursor--self.map-cursor--touch", visible: :visible
    assert_equal true, evaluate_script("touchMoveBlocked()")
    page.execute_script("sendTouch('pointermove', touchPoint.x + 30, touchPoint.y + 20)")
    screenshot "map-touch-cursor"

    prevented = page.evaluate_script(<<~JS)
      (() => {
        sendTouch("pointerup", touchPoint.x + 30, touchPoint.y + 20)
        const click = new MouseEvent("click", { bubbles: true, cancelable: true, detail: 1 })
        document.querySelector(".overview__stage-svg").dispatchEvent(click)
        return click.defaultPrevented
      })()
    JS
    assert_equal true, prevented
    assert_selector ".map-cursor--self.map-cursor--touch", visible: :visible
  end
end
